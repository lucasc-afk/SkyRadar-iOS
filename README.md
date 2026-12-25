# SkyRadar-iOS

原生 iOS SwiftUI + MapKit + Swift Charts + ActivityKit（Live Activity）即時航班雷達應用程式，採 **Flightradar24 經典淺色系（Light Mode）** 與 **FR24 四大分頁機場看板** 設計，並針對 **iPhone 13 mini（375×812pt）** 進行窄螢幕與鎖定畫面 Live Activity 專屬優化。

## 核心特色
- **100% 獨立運作（無本地伺服器依賴）**：全部 API 皆由原生 Swift `URLSession` `async/await` 直接向真實開源／公開資料源抓取（`opendata.adsb.fi` / `adsb.lol` / `airplanes.live`、`data-cloud.flightradar24.com`、FlightAware、`hexdb.io`、`Planespotters.net`、`Airport-Data.com`、NOAA METAR & Runways、Wikimedia Commons、Open-Meteo）。
- **60fps 航位推算雷達地圖（MapKit）**：使用 `CADisplayLink` 每秒 60 幀平滑推進飛機位置與航向；支援經典淺色、衛星圖、衛星混合圖、地形等高線圖、深色夜視雷達切換；支援 FR24 經典黃／高度漸層色階、軍機與緊急代碼（7700/7600/7500）高亮、追蹤鎖定（Follow）。
- **完整 FR24 航班詳情卡**：多張實拍照片輪播、ICAO/IATA 雙航班號、起降機場與時區、航廈／登機門／行李轉盤、表定／實際／預計時間、原生 **Swift Charts 速度與高度曲線圖**、完整 Gold 遙測（BARO/GPS/V/S/Track/GS/TAS/IAS/Mach/Wind/OAT）、機身檔案（MSN/機齡/國籍/分類）、近期執飛紀錄與收藏。
- **FR24 四大分頁機場看板**：`General`（實景照、三欄天氣與原始 METAR、Disruptions、Latest Events、7 天統計、NOAA 跑道與頻率）、`Departures` / `Arrivals`（真實時間、狀態圓點、航司 Logo、✈ LIVE 即時高度速度＋點擊原地展開手風琴詳情卡）、`On ground`（地面滑行與停機坪列表）。
- **iPhone 13 mini 專屬鎖定畫面 Live Activity**：顯示航司＋雙航班號＋機型＋註冊號＋狀態、大字體 `出發地 → 目的地` 與航廈／登機門／轉盤＋飛行進度條、ETA＋系統原生自動倒數計時器（`Text(timerInterval:)`）＋剩餘距離、以及底部 4 欄即時遙測（`ALT | SPD | V/S | HDG`）。
- **全域單位即時切換（`@AppStorage` 持久化）**：高度（`ft`/`m`）、速度（`kt`/`km/h`/`mph`）、垂直速度（`fpm`/`m/s`）、距離（`km`/`nm`/`mi`）、溫度（`°C`/`°F`）、時間格式（`24h`/`12h`/`UTC`）。

## 自動打包未簽名 `.ipa`
本倉庫已內建 `project.yml`（XcodeGen）與 `.github/workflows/build-ipa.yml`：
1. 推送至 `main` 後，GitHub Actions 會自動於 `macos-latest` 執行 `xcodegen generate` 與 `xcodebuild`（`CODE_SIGNING_ALLOWED=NO`）。
2. 驗證 `SkyRadarWidgets.appex` 已正確嵌入 `SkyRadar.app/PlugIns/` 後打包成 **`SkyRadar-unsigned.ipa`**。
3. 前往 GitHub Repository → **Actions** → 最新成功的 Workflow Run → 下載 **Artifacts** 中的 `SkyRadar-unsigned-ipa`，即可透過 AltStore / SideStore / Sideloadly / TrollStore 簽名安裝至 iPhone 13 mini。
