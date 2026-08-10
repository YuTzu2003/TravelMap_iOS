使用 **iOS (SwiftUI + MapKit)** 前端與 **FastAPI 後端**，串接OpenWeather API、台灣中央氣象署 (CWA) Open Data 以及LLM，提供即時氣象防災圖層、智慧穿搭/天氣建議、旅程與行程表規劃，並支援行事曆同步與PDF導出分享。

---

## 核心功能

### 1. 氣象與防災地圖 (`WeatherMapView.swift`, `WeatherViewModel.swift`)
* **全台濕度地圖**：動態讀取台灣 22 個縣市的即時濕度，並以不同色彩深淺渲染行政區覆蓋層（基於 `TaiwanCounties.geojson` 邊界繪製）。
* **即時氣象圖磚**：提供 OpenWeather 降雨及雲層半透明氣象圖磚覆蓋層，可由使用者自由切換顯示。
* **強震即時警告**：串接中央氣象署地震 API，於地圖標記顯著有感地震震央，並透過 `NotificationManager` 在前景與背景發送強震警報通知。
* **颱風路徑追蹤**：整合中央氣象署颱風資料，於地圖繪製當前颱風之歷史軌跡與預測路徑。
* **定位天氣與 AI 建議**：即時取得目前定位天氣資訊，並在背景呼叫 LLM 產生簡短生活與穿搭指南。若網路或服務不可用，會自動降級使用可靠的本機天氣摘要（Local Fallback）。
* **多語言支持**：支援繁體中文與英文介面切換。

### 2. 智慧旅行小助手 (`TravelAssistantView.swift`)
* **自然語言行程生成**：使用者可輸入如「今天下午想去三個親子室內景點」，由 LLM 識別意圖、提取關鍵字與建議站點數量。
* **真實景點檢索**：自動透過 `MapKitSearchService` (Apple MapKit `MKLocalSearch`) 尋找目的地或定位周邊的真實地標與店家。
* **一鍵存檔**：可直接將小助手推薦的路線與景點儲存為使用者的正式旅程。

### 3. 多日旅程管理與行程規劃 (`TripsView.swift`, `TripDayView.swift`)
* **多日旅程管理**：建立起訖日期後，系統會自動在資料庫生成每日的子行程 (`TripDays`)。
* **自訂拜訪順序**：支援拖拽手勢調整 (Reorder) 每日景點的拜訪順序。
* **景點天氣快照**：自動查詢景點在行程當日的天氣快照並寫回資料庫。
* **AI 每日旅遊建議**：結合當天所有景點的天氣，呼叫 LLM 產出量身打造的：天氣重點、穿搭指南、攜帶物品、注意事項、時程規劃及交通建議。
* **行事曆同步**：一鍵將行程景點及抵達/離開時間同步至 iOS 內建行事曆（使用 `EventKit` 並防重複匯入）。
* **PDF 行程匯出**：生成美觀的 PDF 行程大綱與 AI 建議，並開啟 iOS 分享面板進行分享與列印。

---

## 後端 REST API 規格

後端基於 **FastAPI** 架構，配合 **SQL Server**。

### 1. 使用者認證與管理 (Auth & User)
* `POST /auth/register` - 註冊新帳戶（密碼進行 Bcrypt 雜湊，並返回 JWT Token）。
* `POST /auth/login` - 登入驗證帳密，返回 JWT Token。
* `GET /users/me` - 取得當前登入使用者的個人資料 *(客戶端呼叫)*。
* `PUT /users/me/password` - 修改當前登入使用者的密碼 *(客戶端呼叫)*。

### 2. 旅程管理 (Trips)
* `GET /trips` - 取得當前使用者所有旅程列表。
* `POST /trips` - 建立新旅程（自動生成對應天數的 `TripDays`）。
* `GET /trips/{trip_id}` - 取得特定旅程詳細內容（含每日日程列表）。
* `PUT /trips/{trip_id}` - 更新旅程基本資料。
* `DELETE /trips/{trip_id}` - 刪除旅程（級聯刪除行程日、景點、天氣快照與建議）。

### 3. 每日行程管理 (Trip Days)
* `GET /trip-days/{day_id}` - 取得每日行程詳情（含景點列表、最新 AI 旅行建議）。
* `PUT /trip-days/{day_id}` - 修改每日行程的標題或備註。
* `PUT /trip-days/{day_id}/locations/reorder` - 調整當日景點的拜訪順序。
* `POST /trip-days/{day_id}/advice` - 儲存針對該日的 AI 旅行與天氣建議。

### 4. 景點與天氣管理 (Locations & Weather)
* `POST /trip-days/{day_id}/locations` - 在該日程新增景點（包含經緯度、時間與交通方式）。
* `PUT /locations/{location_id}` - 修改景點資訊。
* `DELETE /locations/{location_id}` - 刪除景點（並自動清理對應的天氣快照）。
* `POST /locations/{location_id}/weather-snapshots` - 儲存景點對應的時間點天氣快照（溫度、體感溫度、濕度、降雨機率、風速等）。

### 5. 診斷與測試 (Diagnostics)
* `GET /` - 後端運行狀態確認。
* `GET /db-test` - SQL Server 連線狀態診斷與使用者數量統計。

---

## 執行專案

#### 後端 FastAPI 啟動方式
1. **資料庫環境**：確保本機 SQL Server 已啟動，並已依 [app/script.sql](file:///D:/others/TravelMap_iOS/app/script.sql) 結構建立並配置 `WeatherTravel` 資料庫。
2. **安裝套件**：
   ```bash
   pip install -r requirements.txt
   # 或使用 uv
   uv sync
   ```
3. **設定資料庫連線**：確認 [app/database.py](file:///D:/others/TravelMap_iOS/app/database.py) 的 `SERVER`、`DATABASE` 等連線設定正確。
4. **啟動後端服務**：
   ```bash
   uvicorn app.api:app --host 0.0.0.0 --port 8000
   ```

#### iOS 專案啟動方式
1. **開啟專案**：在 macOS 上使用 Xcode 開啟 [WeatherMap.xcodeproj](file:///D:/others/TravelMap_iOS/WeatherMap.xcodeproj)。
2. **API 與後端配置**：
   編輯 [WeatherMap/APIConfig.swift](file:///D:/others/TravelMap_iOS/WeatherMap/APIConfig.swift) 並填入對應的資訊：
   * `backendBaseURL`：填入後端服務的實體 IP（例如：`http://192.168.x.x:8000`）。
   * `openWeatherAPIKey`：OpenWeather API 金鑰。
   * `cwaAPIKey`：中央氣象署開放資料授權碼。
   * `travelAIBaseURL` 與 `travelAIModelName`：AI 模型服務網址與名稱。