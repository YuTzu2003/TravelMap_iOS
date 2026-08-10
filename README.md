本專案為整合 **iOS (SwiftUI + MapKit)** 與 **FastAPI 後端** 的天氣地圖與旅程規劃 App。結合OpenWeather API、中央氣象署資訊及語言模型，提供氣象防災圖層、穿搭/天氣建議與行程規劃管理。

---

### 功能

1. **氣象與防災地圖**
   * **濕度地圖**：22個縣市即時濕度，動態渲染行政區覆蓋層。
   * **即時圖磚**：OpenWeather降雨及雲層半透明氣象圖磚。
   * **地震警告**：串接中央氣象署API，標記震央並發送iOS警報通知。
   * **颱風路徑**：繪製颱風預測路徑。

2. **語言模型穿搭與天氣建議**
   * 生成簡短的生活與穿搭指南。

3. **旅程管理與行程規劃**
   * 行程表管理、自訂景點拜訪順序、自動抓取該地標位置天氣並由LLM產出行程建議。
   * 支援**行事曆同步**與**分享行程**。
---

### 執行專案

#### FastAPI
* **環境準備**：確保Windows已安裝並啟動 **SQL Server**，且已建立名為 `WeatherTravel` 的資料庫。
* **安裝套件**：
  ```bash
  pip install -r requirements.txt
  # 或使用 uv
  uv sync
  ```
* **資料庫連線設定**：確認 [app/database.py](file:///D:/others/WeatherMap/app/database.py) 的 `SERVER`、`DATABASE` 等連線設定正確。
* **啟動後端服務**：
  ```bash
  uvicorn app.api:app --host 0.0.0.0 --port 8000
  ```

#### API Config 建置
* **開啟專案**：在 macOS上使用Xcode開啟 [WeatherMap.xcodeproj](file:///D:/others/WeatherMap/WeatherMap.xcodeproj)。
* **API 與後端配置**：
  編輯 [WeatherMap/APIConfig.swift](file:///D:/others/WeatherMap/WeatherMap/APIConfig.swift) 並填入對應的資訊：
  * `backendBaseURL`：填入後端主機的實體 IP。
  * `openWeatherAPIKey`：OpenWeather API 金鑰。
  * `cwaAPIKey`：中央氣象署授權碼。
  * `travelAIBaseURL` 與 `travelAIModelName`：AI 模型服務網址與名稱。