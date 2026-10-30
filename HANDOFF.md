# 駅の天気予報ウィジェット 引き継ぎメモ

## 概要
駅に設置されている「駅の天気予報」看板(気圧の変化で4つのランプのどれかが点灯する)を、
iOSのウィジェットとして再現する。レトロで実物に忠実な見た目が売り。
気圧の取得は WeatherKit(既存アプリ Sunliner と同じ方式)。

## 動作仕様
- 4つのランプ(実機と同じ配置):左上「よくなるでしょう」/ 右上「下り坂」/ 左下「上り坂」/ 右下「わるくなるでしょう」
- 必ずどれか1つが点灯する
- 判定方法(アプリで設定し、ウィジェットごとに上書きも可)
  - 気象庁の予報(デフォルト、リリースビルドではこれだけ):気象庁の降水確率と天気を4つのランプに置き換える(`JMAJudge`)。
    自前で天気を予想して公開すると気象業務法の予報業務許可が要るので、独自の予想は加えない
  - 以下の2つは DEBUG ビルドでだけ選べる(横ばいのときは1013hPaを基準に上り坂か下り坂に振り分け)
  - 気圧の変化量:現在 − 3時間前(3h換算)。強い変化 ±1.0、弱い変化 ±0.3 hPa
  - 予報気圧:10時間後の予報 − 現在。強い変化 ±3.0、弱い変化 ±1.0 hPa
- 地点:現在地 / 指定地点(アプリで設定し、ウィジェットごとに上書きも可)
- フッターは気象庁方式なら「〇〇付近(予報区域名)-10時間後の予報です」、気圧の方式なら「〇〇中心20Km圏内-10時間後の予報です」。〇〇は駅名設定(デフォルトは「当駅」)
- タイムラインは気象庁方式なら60分ごと、気圧の方式なら30分ごとに更新

## ファイル構成とターゲット
| ファイル | アプリ | Widget |
|---|---|---|
| StationForecast.swift(ランプの種類、判定方法、しきい値) | ○ | ○ |
| SharedSettings.swift(App Groupでの設定共有、最終位置) | ○ | ○ |
| SignFonts.swift(フォント、金文字タイトル、注意書きの枠) | 任意 | ○ |
| StationWeatherWidget.swift(ビュー、Widget定義、@main Bundle) | | ○ |
| StationWeatherProvider.swift(Intent、WeatherKit、位置取得) | | ○ |
| JMAForecastService.swift(気象庁の予報の取得、予報区域の特定、ランプへの置き換え) | | ○ |
| ForecastSettingsView.swift(アプリの設定画面、場所検索) | ○ | |
| Fonts/*.ttf(OFLライセンス) | 任意 | ○ |

## セットアップのTODO
- [ ] アプリとWidgetの両方のApp IDでWeatherKitを有効にする
- [ ] 両方のターゲットでApp Groupを有効にし、`SharedStore.appGroupID` を実際のIDに書き換える
- [ ] Widget側のInfo.plistに `NSWidgetWantsLocation = YES` と `UIAppFonts`(Fonts/Info.plist-snippet.xml の内容)を追加する
- [ ] アプリ側のInfo.plistに `NSLocationWhenInUseUsageDescription` を追加する
- [ ] 既存のWidgetBundleがある場合は、StationWeatherWidget.swift の `@main StationWeatherBundle` を削除して既存のBundleに追加する
- [ ] OFLのライセンス表記をアプリ内に表示する

## まだ実機で確認できていない点(ビルド未確認のコード)
- `CaptionPlate` の `.fixedSize()` による幅揃えが小さいウィジェットで収まるか
- AppIntentの `Switch / Case / DefaultCase` によるパラメータサマリー
- フォントのPostScript名:`ZenMaruGothic-Bold`(看板の文字はすべてこの1書体)

## 今後の候補
- アプリの設定画面の上部に、ウィジェットと同じパネルをプレビュー表示する
- 取得に失敗したとき、前回の結果をキャッシュから表示する
- 判定のしきい値をアプリで調整できるようにする
