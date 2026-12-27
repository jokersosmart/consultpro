# ConsultPro 顧問服務預約系統 - 系統規格文件與實作 SOP

**作者：Joker**

## 1. 系統概述

ConsultPro 是一套專為專業顧問（如企業顧問、行銷策略、財務規劃師、心理諮商師等）設計的預約與客戶管理系統。系統採用 Supabase 作為後端資料庫與驗證服務，提供客戶端（Client）與顧問端（Consultant）雙向介面。與傳統服務預約不同，ConsultPro 強調「預約前的需求評估（Intake Forms）」與「諮詢後的專業筆記（Consultation Notes）」，確保顧問能提供高價值的專業服務。

### 1.1 核心功能
- **客戶端（App/Web）**：瀏覽顧問簡介與專長、填寫預約前評估問卷、選擇時段建立預約、查看諮詢筆記與後續行動建議、留下評價。
- **顧問端（Dashboard）**：設定個人排程規則、管理可預約時段、查看客戶提交的評估問卷、撰寫諮詢筆記與後續建議、查看評價與更新個人檔案。

## 2. 資料模型設計 (Data Model)

資料庫設計遵循正規化原則，主要分為顧問管理、預約互動與諮詢記錄三大區塊。

### 2.1 顧問與排程管理
- `consultants`：顧問基本資訊，包含專長標籤（`specialty_tags`）、時薪（`hourly_rate`）及平均評分（`rating_avg`）。
- `schedule_settings`：顧問的每週排程規則，設定每週幾的工作時間、每場諮詢的分鐘數（`slot_duration`）及緩衝時間（`buffer_minutes`）。
- `available_slots`：根據排程規則產生的可預約時段，包含會議類型（`meeting_type`）與線上會議連結（`meeting_url`）。

### 2.2 預約與互動核心
- `bookings`：預約單。記錄客戶、顧問、選定時段，並包含狀態（`pending`, `confirmed`, `completed`, `cancelled`）及諮詢費用。
- `intake_forms`：預約前評估問卷。客戶在預約時填寫目前面臨的挑戰（`current_challenge`）與期望目標（`desired_goal`），讓顧問能在諮詢前充分準備。

### 2.3 諮詢記錄與評價
- `consultation_notes`：顧問在諮詢後填寫的專業筆記，包含摘要（`summary`）、關鍵發現（`key_findings`）與後續行動建議（`action_items`）。
- `reviews`：客戶評價。僅在預約狀態為 `completed` 時允許提交。

## 3. 資料安全與 RLS 政策 (Security)

系統全面啟用 Supabase 的 Row Level Security (RLS)，確保資料隔離。

| 資料表 | 讀取權限 (SELECT) | 新增/修改/刪除權限 (INSERT/UPDATE/DELETE) |
|--------|-------------------|-------------------------------------------|
| `profiles` | 使用者僅能讀取自己的資料 (`auth.uid() = id`) | 使用者僅能修改自己的資料 |
| `consultants` | 所有人可讀取（顧問公開資訊） | 僅顧問擁有者可操作 |
| `available_slots` | 所有人可讀取（客戶需查看空檔） | 僅顧問擁有者可操作 |
| `bookings` | 客戶可看自己的預約；顧問可看指派給自己的預約 | 客戶僅能新增/修改/取消自己的預約；顧問可確認/完成預約 |
| `intake_forms` | 客戶可看自己提交的問卷；指派顧問可看 | 客戶可新增/更新自己的問卷；指派顧問可更新（補充意見） |
| `consultation_notes` | 指派顧問可看；客戶可看自己預約的筆記 | 僅指派顧問可新增/更新筆記 |
| `reviews` | 所有人可查看公開評價 | 客戶僅能新增/更新自己已完成預約的評價 |
| `schedule_settings` | 所有人可讀取 | 僅顧問擁有者可操作 |

### 3.1 自動化觸發器 (Triggers)
- `handle_booking_insert`：當預約狀態變更為 `confirmed` 時，自動將 `available_slots` 標記為已預約。
- `handle_booking_cancel`：當預約被取消時，自動釋放該時段。
- `handle_new_user`：當新使用者註冊時，自動在 `profiles` 建立對應的記錄。
- `update_consultant_rating`：當新增評價時，自動更新該顧問的平均評分與總評價數。

## 4. 實作 SOP (Standard Operating Procedure)

本 SOP 旨在幫助開發者或顧問從零到一建置此系統。

### 步驟一：系統初始化與資料庫建立
1. 在 Supabase 建立新專案（`consultpro`）。
2. 執行 DDL 腳本（`001_create_schema.sql`）建立所有資料表與 RLS 政策。
3. 建立初始顧問帳號，並將其 UUID 填入 `consultants` 資料表以完成顧問註冊。

### 步驟二：前端開發與整合
1. **客戶端介面**：使用 React Native 或 Next.js，整合 Supabase Auth 進行登入。首頁需展示顧問列表與專長篩選。
2. **問卷與預約邏輯**：客戶選擇顧問與時段後，前端需收集 `intake_forms` 資料，並同時建立 `bookings` 記錄。
3. **顧問端後台**：建立後台管理介面，僅限顧問登入。提供排程設定（`schedule_settings`）的 CRUD 介面，並可批量產生 `available_slots`。

### 步驟三：會議連結與通知系統
1. 整合 Zoom/Teams API 或使用第三方 Calendly 服務，自動產生 `meeting_url` 並寫入 `available_slots`。
2. 建立 Edge Function，當預約狀態變更為 `confirmed` 時，發送 Email 通知客戶與顧問，附上會議連結與問卷摘要。

### 步驟四：測試與部署
1. 模擬客戶填寫問卷與預約流程，確認顧問端能正確讀取 `intake_forms`。
2. 模擬顧問填寫 `consultation_notes`，確認客戶端能正確讀取。
3. 部署至生產環境，確保 `.env` 中的 Supabase URL 與 API Key 正確無誤。

## 5. 版本控制與反悔機制 (Git Workflow)

在開發過程中，應嚴格遵循版本控制，並保留反悔機制。

### 5.1 開發流程
```mermaid
graph LR
    A[工作目錄] -->|git add| B[索引]
    B -->|git commit| C[本地儲存庫]
    C -->|git push| D[遠端儲存庫]
    
    B -->|git reset HEAD| A
    C -->|git reset --soft| B
    C -->|git reset --hard| A
    D -->|git revert| E[新增反向 Commit 到 C]
```

### 5.2 資料庫變更流程
當需要修改資料庫結構時，必須建立新的 Migration 檔案（如 `002_update_intake_forms.sql`），並透過 Supabase CLI 或 Dashboard 執行，切勿直接修改舊有 Migration。


## 共用預約核心整合提案（2026-12-28，待審議）

**狀態：提案／隔離原型契約已測，不是已核准產品需求、正式程式碼、資料庫遷移或已部署功能。** 既有規格及勾選狀態保持不變。

### 問題與建議方向
四個既有專案共用「可預約時段、建立請求、確認、取消」的基本問題，不宜再開發第五套重複 App。優先在 BookEase 的既有預約 API 與資料庫層驗證共通契約，再以 adapter 整合顧問平台與兩套 Supabase 規格。各產品既有業務流程、介面及資料保留，不共用敏感資料。共通契約應確保：

- 相同租戶與資源的時段排他；允許多筆 pending 競爭但一個時段僅一筆 confirmed，確認與競爭者狀態處理須在同一資料庫交易。
- 顧客／租戶範圍內的 request idempotency key；同 key 同請求回原結果、同 key 不同時段拒絕。顧客只能讀取／取消自己的預約；授權提供者確認／取消自己的時段；跨租戶不得讀取或修改。
- 取消釋放占用，重複取消、確認結果可安全重送；已取消／衝突請求不能復活；已開始的新請求或首次確認／取消拒絕（保守候選規則，待各產品確認）。
- 取消期限由各產品政策決定；BookEase 原有已確認顧客 24 小時政策保留，不直接套用至其他產品。時區、hold 期限、取消與雙方確認細節須另確認。

### 隔離原型證據
本地、合成資料 Python 3.12.16／SQLite 3.55.0 原型，兩個獨立 DB connection 同時競爭，10/10 契約測試通過；另執行 25 輪完整 suite（250 次測例執行），全部通過；移除時間檢查與 idempotency payload 比較的測試副本，2/2 行為測試如預期失敗。涵蓋雙重確認、重送、跨租戶／顧客隔離、時段重疊、取消釋放、確認取消競爭、開始時間及選填 24 小時邊界。交接檔名 `booking-core-prototype.tar.gz`（SHA-256 `62319289c6a8b8d29730b4ffbe47e6ed7a6843f7abd769916d08faaf3d37a07f`），含來源、原型及測試實錄；未提交程式碼至本 repo。未驗證正式 MySQL/TiDB/PostgreSQL 交易隔離、RLS、Auth、負載、付款、訊息、裝置或 CI；不應視為現有系統通過驗收。

### 來源（固定版本）
- [BookEase：交易程式碼](https://github.com/jokersosmart/booking-system/blob/06f4cadc2c3be08aeb8d28ef2d517507a7566446/src/server/db.ts#L265-L328)
- [ConsultPro 規格](https://github.com/jokersosmart/consultpro/blob/adc848797aa3a8c40fade2ca233d41e57878dec6/consultpro_specification.md)
- [BeautyBook 規格](https://github.com/jokersosmart/beautybook/blob/a10e04d6b75ad37f188d80c3803951d41cf5346f/beautybook_specification.md)
- [顧問預約平台：既有 API](https://github.com/jokersosmart/consultant_booking_platform/blob/aaa5c15b4ff01f52c4bfbe1cc6dfd64a38a68e6a/server/routers.ts#L54-L130)
- [原始技能接案構想 #738](https://github.com/jokersosmart/grok-bot/issues/738)：請求→回應→最終確認，另有跨區、翻譯、競標與押金議題；本次單方提供者確認原型不等同雙方交易成交。上述功能不在本次實作範圍。

### ConsultPro 專屬待辦（尚未執行）
- 保留顧問排程、Intake Forms、Consultation Notes 與 Reviews；以 consultant ID 作為資源，表單、筆記欄位授權獨立處理。
- [SQL 81–121](https://github.com/jokersosmart/consultpro/blob/adc848797aa3a8c40fade2ca233d41e57878dec6/consultpro_migrations/001_create_schema.sql#L81-L121) 的 partial unique 只限定相同 start_time 且 is_booked=false；[220–255](https://github.com/jokersosmart/consultpro/blob/adc848797aa3a8c40fade2ca233d41e57878dec6/consultpro_migrations/001_create_schema.sql#L220-L255) 僅 INSERT confirmed 標記占用，pending→confirmed UPDATE 未見對應 trigger，cancel 會釋放；[342–356](https://github.com/jokersosmart/consultpro/blob/adc848797aa3a8c40fade2ca233d41e57878dec6/consultpro_migrations/001_create_schema.sql#L342-L356) 隔離 owner row 但未明確限制欄位與轉移狀態。這是靜態差異，未在正式 DB 執行。
- [ ] 建立新的 PostgreSQL migration 候選（不改舊 migration），資源區間排他／claim table、交易 RPC、跨欄位 FK 與限制直接狀態修改。
- [ ] 以獨立合成測試 DB 實跑 10 項核心契約，加上 RLS／顧問指派與表單筆記可見性；再審查回滾及介接。
