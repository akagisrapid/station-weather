# App Store 提出メモ

## URL

| 項目 | 値 |
|---|---|
| プライバシーポリシー | https://akagisrapid.github.io/station-weather-support/privacy.html |
| サポート | https://akagisrapid.github.io/station-weather-support/ |

本体リポジトリが Private なので、公開用の [station-weather-support](https://github.com/akagisrapid/station-weather-support)（GitHub Pages）に置いている。ポリシーを変えるときはあちらの `privacy.md` を直す。

## App Privacy（栄養ラベル）

**データを収集する** と答える。

| データの種類 | 用途 | ユーザーに紐付く | トラッキング |
|---|---|---|---|
| 位置情報 > 正確な位置情報 | App の機能 | いいえ | いいえ |

根拠:
- 予報する地点の緯度経度を WeatherKit に送っている（`Widget/StationWeatherProvider.swift` の `PressureService.fetch`）
- 取得精度は `kCLLocationAccuracyKilometer` だが、送る座標は丸めていない。Apple の定義では小数点以下3桁以上の緯度経度は「正確な位置情報」になる。座標を小数点以下2桁に丸めれば「おおよその位置情報」と答えられる
- アカウント・解析・広告 SDK はない。端末内の保存は App Group の UserDefaults だけ（`Shared/SharedSettings.swift`）
- 場所検索の入力文字は MapKit に送るが、検索のためだけに使う一時的な送信なので収集には当たらない

## 審査メモ（App Review Information の Notes）

```
本アプリの主な機能はホーム画面のウィジェットです。
ウィジェットを追加すると、駅にある「駅の天気予報」看板のように、気圧の変化から10時間後の天気の傾向を4つのランプのどれかで表示します。
アプリ本体はウィジェットの設定画面です（予報する地点・判定方法・駅名）。
位置情報を許可しない場合でも、「指定した地点」を選べば利用できます。
```

## その他の回答

| 項目 | 回答 |
|---|---|
| カテゴリ | 天気 |
| 輸出コンプライアンス | 独自の暗号化なし（`ITSAppUsesNonExemptEncryption = NO` 設定済み） |
| 年齢制限 | すべて「なし」 |
| 対応機種 | iPhone / iPad（`TARGETED_DEVICE_FAMILY = 1,2`。iPad のスクリーンショットも必要） |
| 著作権表示 | 2026 shuya |

## 出典表示

- WeatherKit: ウィジェットに ` Weather`、アプリの設定画面に法的表示ページへのリンク
- フォント（Zen Maru Gothic, SIL OFL 1.1）: アプリの設定画面にライセンス全文
