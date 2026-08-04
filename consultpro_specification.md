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
