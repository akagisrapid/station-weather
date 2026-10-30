import CoreLocation
import Foundation

// Widget Extension 用
//
// 気象庁の予報(降水確率と天気)をそのまま4つのランプに置き換える。
// 自前で天気を予想して公開すると気象業務法の予報業務許可が必要になるので、
// ここでは気象庁の予報に独自の予想を加えない。
//
// 気象庁の JSON は公式 API ではないので、形が変わったら取得失敗として扱う

// MARK: - 予報の値

struct JMAReading: Sendable {
    /// 天気の大分類(天気コードの百の位)
    enum Category: Sendable {
        case sunny, cloudy, rain, snow

        init?(code: String) {
            switch code.first {
            case "1": self = .sunny
            case "2": self = .cloudy
            case "3": self = .rain
            case "4": self = .snow
            default:  return nil
            }
        }
    }

    /// 予報区域名(例: 埼玉県南部)
    let areaName: String
    /// 今の6時間ごとの降水確率 (%)
    let popNow: Int
    /// 10時間後の6時間ごとの降水確率 (%)
    let popLater: Int
    /// 10時間後の天気の大分類
    let laterCategory: Category
    /// 10時間後の天気の文言(例: くもり 夜 雨)
    let laterText: String
}

// MARK: - ランプへの置き換え

/// 降水確率と天気 → ランプ。独自の予想は加えず、気象庁の予報を置き換えるだけ
struct JMAJudge: Sendable {
    func judge(_ r: JMAReading) -> StationForecast {
        let now = r.popNow, later = r.popLater
        let sunny = r.laterCategory == .sunny

        if later >= 50 || r.laterCategory == .rain || r.laterCategory == .snow { return .worse }
        if now >= 50 { return later <= 20 ? .better : .uphill }
        if later >= 30 { return .downhill }
        if later < now { return later <= 10 && sunny ? .better : .uphill }
        if later > now { return .downhill }
        // 変わらない
        if sunny { return .better }
        return later <= 10 ? .uphill : .downhill
    }
}

// MARK: - 取得

enum JMAForecastService {
    enum Failure: Error { case noArea, noData }

    static func fetch(at location: CLLocation) async throws -> JMAReading {
        let area = try await JMAAreaResolver.resolve(location)
        let url = URL(string: "https://www.jma.go.jp/bosai/forecast/data/forecast/\(area.office).json")!
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.noData }

        // [0] が3日先までの予報、[1] が週間予報
        guard let report = try JSONDecoder().decode([Report].self, from: data).first
        else { throw Failure.noData }

        let now = Date.now
        let later = now.addingTimeInterval(10 * 3600)

        // 天気と降水確率は、どちらも一次細分区域(class10)ごとに入っている
        guard let weatherSeries = report.timeSeries.first(where: { $0.areas.contains { $0.weatherCodes != nil } }),
              let popSeries = report.timeSeries.first(where: { $0.areas.contains { $0.pops != nil } }),
              let weatherArea = weatherSeries.area(area.class10),
              let popArea = popSeries.area(area.class10),
              let codes = weatherArea.weatherCodes,
              let pops = popArea.pops
        else { throw Failure.noData }

        // 天気:10時間後を含む日の予報
        let wi = weatherSeries.index(covering: later)
        guard wi < codes.count, let category = JMAReading.Category(code: codes[wi]) else { throw Failure.noData }
        let text = (weatherArea.weathers.flatMap { wi < $0.count ? $0[wi] : nil } ?? "")
            .replacingOccurrences(of: "\u{3000}", with: " ")

        // 降水確率:今と10時間後を含む6時間の枠
        guard let popNow = pop(pops, at: popSeries.index(covering: now)),
              let popLater = pop(pops, at: popSeries.index(covering: later))
        else { throw Failure.noData }

        return JMAReading(areaName: area.name, popNow: popNow, popLater: popLater,
                          laterCategory: category, laterText: text)
    }

    /// 空欄の枠があれば、その先で最初に値がある枠を使う
    private static func pop(_ pops: [String], at index: Int) -> Int? {
        guard index < pops.count else { return nil }
        return pops[index...].compactMap { Int($0) }.first
    }

    // forecast/{office}.json のうち使う部分だけ
    private struct Report: Decodable {
        let timeSeries: [TimeSeries]
    }

    private struct TimeSeries: Decodable {
        let timeDefines: [String]
        let areas: [Area]

        func area(_ code: String) -> Area? {
            areas.first { $0.area.code == code }
        }

        /// date を含む枠(date 以前で最後に始まる枠)。まだ始まっていなければ先頭
        func index(covering date: Date) -> Int {
            let formatter = ISO8601DateFormatter()
            return timeDefines.lastIndex { define in
                guard let start = formatter.date(from: define) else { return false }
                return start <= date
            } ?? 0
        }
    }

    private struct Area: Decodable {
        struct Code: Decodable { let name: String; let code: String }
        let area: Code
        let weatherCodes: [String]?
        let weathers: [String]?
        let pops: [String]?
    }
}

// MARK: - 位置 → 予報区域

/// CLGeocoder で市区町村名を求め、気象庁の area.json で
/// 市町村(class20)→ class15 → 一次細分区域(class10)→ 府県予報区(office)とたどる
enum JMAAreaResolver {
    struct ResolvedArea: Codable, Sendable {
        /// 府県予報区のコード(forecast/{office}.json)
        let office: String
        /// 一次細分区域のコード(予報の areas の code)
        let class10: String
        /// 表示用の予報区域名
        let name: String
    }

    private static let areaURL = URL(string: "https://www.jma.go.jp/bosai/common/const/area.json")!
    private static let areaCacheMaxAge: TimeInterval = 30 * 24 * 3600
    private static let resolvedKey = "jmaResolvedAreas"

    static func resolve(_ location: CLLocation) async throws -> ResolvedArea {
        let key = cacheKey(location)
        if let cached = loadResolved()[key] { return cached }

        let table = try await loadAreaTable()
        guard let placemark = try await CLGeocoder()
            .reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "ja_JP")).first,
              let area = match(placemark, in: table)
        else { throw JMAForecastService.Failure.noArea }

        var all = loadResolved()
        if all.count > 200 { all.removeAll() }  // 旅行などで増えすぎたら作り直す
        all[key] = area
        saveResolved(all)
        return area
    }

    // MARK: 照合

    private static func match(_ p: CLPlacemark, in t: AreaTable) -> ResolvedArea? {
        guard let pref = p.administrativeArea, let prefCode = prefectureCodes[pref] else { return nil }
        // class20 のコードは先頭2桁が都道府県コード(同名の市町村を区別する)
        let candidates = t.class20s.filter { $0.key.hasPrefix(prefCode) }

        let locality = p.locality ?? ""
        let sub = p.subLocality ?? ""
        // 政令指定都市は区ごと(例: さいたま市大宮区)、それ以外は市町村ごと
        let names = [locality + sub, locality, sub].filter { !$0.isEmpty }

        var code20 = names.compactMap { name in
            candidates.first { $0.value.name == name }?.key
        }.first
        // 区名の付き方が違うときは、市の名前で始まる区域で代用する
        if code20 == nil, !locality.isEmpty {
            code20 = candidates.filter { $0.value.name.hasPrefix(locality) }.keys.sorted().first
        }

        guard let code20,
              let code15 = t.class20s[code20]?.parent,
              let code10 = t.class15s[code15]?.parent,
              let c10 = t.class10s[code10],
              let office = c10.parent,
              let o = t.offices[office]
        else { return nil }

        return ResolvedArea(office: office, class10: code10, name: displayName(office: o.name, class10: c10.name))
    }

    /// 「南部」だけでは分からないので、県名を前に付ける(北海道や奄美などは区域名だけで通じる)
    private static func displayName(office: String, class10: String) -> String {
        guard let last = office.last, "都府県".contains(last), !class10.hasPrefix(office) else { return class10 }
        return office + class10
    }

    // MARK: 位置ごとのキャッシュ(App Group の UserDefaults)

    private static var defaults: UserDefaults { UserDefaults(suiteName: SharedStore.appGroupID) ?? .standard }

    /// 約1km単位(緯度経度0.01度)
    private static func cacheKey(_ loc: CLLocation) -> String {
        let lat = Int((loc.coordinate.latitude * 100).rounded())
        let lon = Int((loc.coordinate.longitude * 100).rounded())
        return "\(lat),\(lon)"
    }

    private static func loadResolved() -> [String: ResolvedArea] {
        guard let data = defaults.data(forKey: resolvedKey),
              let dict = try? JSONDecoder().decode([String: ResolvedArea].self, from: data)
        else { return [:] }
        return dict
    }

    private static func saveResolved(_ dict: [String: ResolvedArea]) {
        guard let data = try? JSONEncoder().encode(dict) else { return }
        defaults.set(data, forKey: resolvedKey)
    }

    // MARK: area.json(App Group のコンテナに30日キャッシュ)

    private struct AreaTable: Decodable {
        struct Node: Decodable { let name: String; let parent: String? }
        let offices: [String: Node]
        let class10s: [String: Node]
        let class15s: [String: Node]
        let class20s: [String: Node]
    }

    private static var areaFileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStore.appGroupID)?
            .appendingPathComponent("jma-area.json")
    }

    private static func loadAreaTable() async throws -> AreaTable {
        let cached = areaFileURL.flatMap { try? Data(contentsOf: $0) }
        let modified = areaFileURL.flatMap {
            try? FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as? Date
        }
        if let cached, let modified, Date.now.timeIntervalSince(modified) < areaCacheMaxAge,
           let table = try? JSONDecoder().decode(AreaTable.self, from: cached) {
            return table
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: areaURL)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw JMAForecastService.Failure.noData }
            let table = try JSONDecoder().decode(AreaTable.self, from: data)
            if let url = areaFileURL { try? data.write(to: url, options: .atomic) }
            return table
        } catch {
            // 取り直せなければ、古いキャッシュでも使う
            if let cached, let table = try? JSONDecoder().decode(AreaTable.self, from: cached) { return table }
            throw error
        }
    }

    /// 都道府県名 → JIS の都道府県コード
    private static let prefectureCodes: [String: String] = {
        let names = ["北海道", "青森県", "岩手県", "宮城県", "秋田県", "山形県", "福島県",
                     "茨城県", "栃木県", "群馬県", "埼玉県", "千葉県", "東京都", "神奈川県",
                     "新潟県", "富山県", "石川県", "福井県", "山梨県", "長野県", "岐阜県",
                     "静岡県", "愛知県", "三重県", "滋賀県", "京都府", "大阪府", "兵庫県",
                     "奈良県", "和歌山県", "鳥取県", "島根県", "岡山県", "広島県", "山口県",
                     "徳島県", "香川県", "愛媛県", "高知県", "福岡県", "佐賀県", "長崎県",
                     "熊本県", "大分県", "宮崎県", "鹿児島県", "沖縄県"]
        return Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, String(format: "%02d", $0 + 1)) })
    }()
}
