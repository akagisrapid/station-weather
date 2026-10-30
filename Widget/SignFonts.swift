import SwiftUI

// Widget Extension(アプリ内でもパネルを表示するならアプリ側も)に含める
//
// 同梱フォント:Fonts/ZenMaruGothic-Bold.ttf(SIL Open Font License 1.1)
// 実物の看板は全体が太めの丸ゴシックなので、この1書体で揃える
// Info.plist の UIAppFonts に登録すること
//
// 華文圓體(iOSのオンデマンドフォント)の方がナールに近いが、ウィジェットを描画する
// システムのプロセス(WidgetRenderer)がそのファイルを開けず、表示できない

enum SignFont {
  static func font(_ size: CGFloat) -> Font {
    .custom("ZenMaruGothic-Bold", size: size)
  }
}

// MARK: - 金文字タイトル

/// 「駅の天気予報」:実物はグラデーションの弱い、ややくすんだ金+細い影
struct GoldTitle: View {
  let size: CGFloat

  var body: some View {
    let text = Text("駅の天気予報")
      .font(SignFont.font(size))
      .tracking(size * -0.06)

    let w = max(0.5, size * 0.03)
    let outline = Color(red: 0.24, green: 0.16, blue: 0.05)

    text
      .foregroundStyle(
        LinearGradient(
          colors: [
            Color(red: 0.96, green: 0.84, blue: 0.52),
            Color(red: 0.86, green: 0.68, blue: 0.34),
          ],
          startPoint: .top, endPoint: .bottom)
      )
      .background {
        ZStack {
          text.foregroundStyle(outline).offset(x: -w)
          text.foregroundStyle(outline).offset(x: w)
          text.foregroundStyle(outline).offset(y: -w)
          text.foregroundStyle(outline).offset(y: w)
        }
      }
      .shadow(color: .black.opacity(0.85), radius: 0, x: w * 2, y: w * 2)
  }
}

// MARK: - 注意書きの枠

/// 実物の枠:1行目の左右に横線、両端から縦線が2行目まで下り、下の角から短い横線
///  ─── 気象庁の予報で表示します ───
/// └─ 駅の気圧計とは関係ありません ─┘
struct CaptionPlate: View {
  let lines: (String, String)
  let size: CGFloat

  var body: some View {
    let line = Palette.cream.opacity(0.8)
    let lw: CGFloat = max(0.6, size * 0.08)

    VStack(spacing: size * 0.15) {
      HStack(spacing: size * 0.4) {
        Rectangle().fill(line).frame(height: lw)
        Text(lines.0)
          .layoutPriority(1)  // 横線より先に文字幅を確保する
        Rectangle().fill(line).frame(height: lw)
      }
      Text(lines.1)
        .padding(.horizontal, size * 0.9)
    }
    .font(SignFont.font(size))
    .foregroundStyle(Palette.cream)
    .tracking(size * -0.06)  // 写研書体のようなツメ組み
    .lineLimit(1)
    .overlay {
      Canvas { ctx, sz in
        let top = size * 0.65  // 1行目の中心あたり
        let bottom = sz.height - lw / 2
        let stub = size * 0.6  // 2行目の文字の手前まで
        var p = Path()
        p.move(to: CGPoint(x: lw / 2, y: top))
        p.addLine(to: CGPoint(x: lw / 2, y: bottom))
        p.addLine(to: CGPoint(x: stub, y: bottom))
        p.move(to: CGPoint(x: sz.width - lw / 2, y: top))
        p.addLine(to: CGPoint(x: sz.width - lw / 2, y: bottom))
        p.addLine(to: CGPoint(x: sz.width - stub, y: bottom))
        ctx.stroke(p, with: .color(line), lineWidth: lw)
      }
    }
    .fixedSize()  // 2行目の幅に1行目の横線を揃える
  }
}
