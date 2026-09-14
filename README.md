### TravelMap 天氣地圖

TravelMap 是一款結合即時氣象、防災資訊與 AI 智慧行程規劃的 iOS 應用程式。整合中央氣象署與 OpenWeather 資料，並透過 LLM 智慧助手協助使用者規劃與管理多日旅遊行程。

---

#### 系統架構與技術

* **系統架構**：前後端分離架構 (Client-Server Architecture)
* **iOS 前端**：
  * 架構模式：MVVM (Model-View-ViewModel)
  * 開發框架：SwiftUI、Combine、async/await
  * 核心技術：MapKit、EventKit、PDFKit、CoreLocation、UserNotifications
* **後端服務**：
  * 核心框架：FastAPI (Python)
  * 資料庫與 ORM：SQLAlchemy + Microsoft SQL Server (pyodbc)
  * 身分驗證：JWT (JSON Web Token) + Bcrypt 雜湊加密
* **外部整合**：
  * OpenWeather API：即時天氣與雲雨圖磚
  * 台灣中央氣象署 (CWA) 開放資料：全台濕度、有感地震告警、颱風路徑
  * LLM 服務：自然語言意圖分析、穿搭與旅遊建議生成

---

#### 主要功能

* **氣象與防災地圖**：全台 22 縣市濕度分色圖層、降雨/雲層氣象圖磚、顯著有感地震推播告警、颱風歷史與預測路徑、定位即時天氣與穿搭建議。
* **AI 智慧旅行助手**：自然語言意圖解析生成推薦景點、MapKit 真實地標檢索、一鍵轉存為正式行程。
* **多日行程管理**：自訂旅程天數、景點拖曳排序、自動記錄景點天氣快照、AI 產出每日穿搭與交通建議。
* **系統整合應用**：行程一鍵同步至 iOS 行事曆、匯出 PDF 行程表與系統原生分享。

---

#### 環境要求

* **iOS 客戶端**：
  * macOS (Xcode 15.0+)
  * iOS 17.0+ / iPadOS 17.0+
  * Swift 5.9+
* **後端服務**：
  * Python 3.10+
  * Microsoft SQL Server 2019+
  * ODBC Driver 17 或 18 for SQL Server
* **第三方 API 金鑰**：
  * OpenWeather API Key
  * 台灣中央氣象署 (CWA) 授權碼
  * LLM API 服務端點與金鑰

---

#### 快速開始

**1. 後端服務啟動**
```bash
# 使用 pip
pip install -r requirements.txt
uvicorn app.api:app --host 0.0.0.0 --port 8000

# 或使用 uv
uv sync
uv run uvicorn app.api:app --host 0.0.0.0 --port 8000
```

**2. iOS 專案執行**
1. 使用 Xcode 開啟 `WeatherMap.xcodeproj`。
2. 於 `WeatherMap/APIConfig.swift` 設定後端伺服器 IP 與各項 API 金鑰。
3. 選取目標裝置 (iOS 17.0+) 進行編譯與執行。