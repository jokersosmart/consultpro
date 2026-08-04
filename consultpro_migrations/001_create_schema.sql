-- ============================================================
-- ConsultPro 顧問服務預約系統
-- Migration 001: 完整資料表結構與 RLS 政策
-- 專案 ID: cxgftznljjvaboccavjl
-- ============================================================

-- 啟用必要擴充
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================
-- 1. ENUM TYPES
-- ============================================================

CREATE TYPE booking_status AS ENUM (
  'pending',      -- 待確認
  'confirmed',    -- 已確認
  'completed',    -- 已完成
  'cancelled'     -- 已取消
);

CREATE TYPE user_role AS ENUM (
  'client',       -- 一般客戶
  'consultant',   -- 顧問
  'admin'         -- 系統管理者
);

CREATE TYPE meeting_type AS ENUM (
  'online',       -- 線上會議 (Zoom/Teams)
  'offline',      -- 線下見面
  'phone'         -- 電話通話
);

-- ============================================================
-- 2. PROFILES TABLE (擴充 auth.users)
-- ============================================================

CREATE TABLE public.profiles (
  id              UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role            user_role NOT NULL DEFAULT 'client',
  full_name       TEXT,
  phone           TEXT,
  company_name    TEXT,       -- 客戶公司名稱
  job_title       TEXT,       -- 客戶職稱
  avatar_url      TEXT,
  consultant_id   UUID,       -- 若為顧問，關聯其顧問 ID
  created_at      TIMESTAMPTZ DEFAULT NOW(),
  updated_at      TIMESTAMPTZ DEFAULT NOW()
);

COMMENT ON TABLE public.profiles IS '使用者資料檔，擴充 Supabase Auth';
COMMENT ON COLUMN public.profiles.consultant_id IS '若為顧問帳號，此欄位記錄其對應的顧問 ID';

-- ============================================================
-- 3. CONSULTANTS TABLE (顧問資訊)
-- ============================================================

CREATE TABLE public.consultants (
  id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  owner_id        UUID NOT NULL REFERENCES auth.users(id),
  name            TEXT NOT NULL,
  firm_name       TEXT,
  specialty_tags  TEXT[],      -- 專長標籤，如 {企業顧問, 行銷策略, 財務規劃}
  bio             TEXT,
  avatar_url      TEXT,
  hourly_rate     NUMERIC(10, 2),
  credentials     TEXT[],      -- 證照/學歷，如 {MBA, CFA}
  is_active       BOOLEAN DEFAULT TRUE,
  rating_avg      NUMERIC(2, 1) DEFAULT 0,
  total_reviews   INTEGER DEFAULT 0,
  created_at      TIMESTAMPTZ DEFAULT NOW(),
  updated_at      TIMESTAMPTZ DEFAULT NOW()
);

COMMENT ON TABLE public.consultants IS '顧問基本資訊';
COMMENT ON COLUMN public.consultants.owner_id IS '顧問帳號的 auth.uid()';

-- ============================================================
-- 4. AVAILABLE_SLOTS TABLE (可預約時段)
-- ============================================================

CREATE TABLE public.available_slots (
  id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  consultant_id   UUID NOT NULL REFERENCES public.consultants(id) ON DELETE CASCADE,
  start_time      TIMESTAMPTZ NOT NULL,
  end_time        TIMESTAMPTZ NOT NULL,
  is_booked       BOOLEAN DEFAULT FALSE,
  meeting_type    meeting_type DEFAULT 'online',
  meeting_url     TEXT,        -- 線上會議連結
  created_at      TIMESTAMPTZ DEFAULT NOW()
);

-- 確保同一顧問同一時段不會重複
CREATE UNIQUE INDEX idx_consultant_slot_no_overlap
  ON public.available_slots (consultant_id, start_time)
  WHERE is_booked = FALSE;

COMMENT ON TABLE public.available_slots IS '顧問的可預約時段';

-- ============================================================
-- 5. BOOKINGS TABLE (預約單)
-- ============================================================

CREATE TABLE public.bookings (
  id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  client_id       UUID NOT NULL REFERENCES auth.users(id),
  consultant_id   UUID NOT NULL REFERENCES public.consultants(id),
  slot_id         UUID NOT NULL REFERENCES public.available_slots(id),
  status          booking_status NOT NULL DEFAULT 'pending',
  meeting_type    meeting_type DEFAULT 'online',
  meeting_url     TEXT,
  notes           TEXT,        -- 客戶備註
  fee_amount      NUMERIC(10, 2),  -- 諮詢費用
  is_paid         BOOLEAN DEFAULT FALSE,
  created_at      TIMESTAMPTZ DEFAULT NOW(),
  updated_at      TIMESTAMPTZ DEFAULT NOW(),
  cancelled_at    TIMESTAMPTZ,
  cancelled_reason TEXT
);

COMMENT ON TABLE public.bookings IS '客戶的預約記錄';

-- ============================================================
-- 6. INTAKE_FORMS TABLE (預約前評估問卷)
-- ============================================================

CREATE TABLE public.intake_forms (
  id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  booking_id      UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
  client_id       UUID NOT NULL REFERENCES auth.users(id),
  consultant_id   UUID NOT NULL REFERENCES public.consultants(id),
  current_challenge TEXT,     -- 目前面臨的主要挑戰
  desired_goal    TEXT,       -- 希望達成的目標
  urgency_level   INTEGER DEFAULT 3 CHECK (urgency_level BETWEEN 1 AND 5),
  additional_info TEXT,       -- 其他補充資訊
  background_context TEXT,    -- 背景脈絡
  submitted_at    TIMESTAMPTZ DEFAULT NOW(),
  updated_at      TIMESTAMPTZ DEFAULT NOW()
);

COMMENT ON TABLE public.intake_forms IS '客戶在預約前填寫的評估問卷';

-- ============================================================
-- 7. CONSULTATION_NOTES TABLE (顧問諮詢筆記)
-- ============================================================

CREATE TABLE public.consultation_notes (
  id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  booking_id      UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
  consultant_id   UUID NOT NULL REFERENCES public.consultants(id),
  summary         TEXT,       -- 諮詢摘要
  key_findings    TEXT,       -- 關鍵發現
  action_items    TEXT,       -- 後續行動建議
  recommendations TEXT,       -- 專業建議
  follow_up_needed BOOLEAN DEFAULT FALSE,
  follow_up_date  TIMESTAMPTZ,
  created_at      TIMESTAMPTZ DEFAULT NOW(),
  updated_at      TIMESTAMPTZ DEFAULT NOW()
);

COMMENT ON TABLE public.consultation_notes IS '顧問在諮詢後填寫的筆記';

-- ============================================================
-- 8. REVIEWS TABLE (客戶評價)
-- ============================================================

CREATE TABLE public.reviews (
  id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  client_id       UUID NOT NULL REFERENCES auth.users(id),
  consultant_id   UUID NOT NULL REFERENCES public.consultants(id),
  booking_id      UUID NOT NULL REFERENCES public.bookings(id),
  rating          INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment         TEXT,
  is_public       BOOLEAN DEFAULT TRUE,
  created_at      TIMESTAMPTZ DEFAULT NOW()
);

COMMENT ON TABLE public.reviews IS '客戶對顧問的評價';

-- ============================================================
-- 9. SCHEDULE_SETTINGS TABLE (顧問排程設定)
-- ============================================================

CREATE TABLE public.schedule_settings (
  id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  consultant_id   UUID NOT NULL REFERENCES public.consultants(id) ON DELETE CASCADE,
  day_of_week     INTEGER NOT NULL CHECK (day_of_week BETWEEN 0 AND 6),  -- 0=Sun, 6=Sat
  start_time      TIME NOT NULL,   -- 開始時間（例如 09:00）
  end_time        TIME NOT NULL,   -- 結束時間（例如 17:00）
  slot_duration   INTEGER NOT NULL DEFAULT 60,  -- 每個時段的分鐘數
  buffer_minutes  INTEGER DEFAULT 15,  -- 時段間緩衝時間
  is_active       BOOLEAN DEFAULT TRUE,
  UNIQUE(consultant_id, day_of_week)
);

COMMENT ON TABLE public.schedule_settings IS '顧問的每週排程規則';

-- ============================================================
-- 10. TRIGGERS: auto-update timestamps
-- ============================================================

CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER profiles_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION handle_updated_at();
CREATE TRIGGER consultants_updated_at BEFORE UPDATE ON public.consultants FOR EACH ROW EXECUTE FUNCTION handle_updated_at();
CREATE TRIGGER bookings_updated_at BEFORE UPDATE ON public.bookings FOR EACH ROW EXECUTE FUNCTION handle_updated_at();
CREATE TRIGGER intake_forms_updated_at BEFORE UPDATE ON public.intake_forms FOR EACH ROW EXECUTE FUNCTION handle_updated_at();
CREATE TRIGGER consultation_notes_updated_at BEFORE UPDATE ON public.consultation_notes FOR EACH ROW EXECUTE FUNCTION handle_updated_at();

-- ============================================================
-- 11. TRIGGER: 預約時自動標記時段為已預約
-- ============================================================

CREATE OR REPLACE FUNCTION public.handle_booking_insert()
RETURNS TRIGGER AS $$
BEGIN
  UPDATE public.available_slots
  SET is_booked = TRUE
  WHERE id = NEW.slot_id;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER booking_slot_mark
  AFTER INSERT ON public.bookings
  FOR EACH ROW
  WHEN (NEW.status = 'confirmed')
  EXECUTE FUNCTION handle_booking_insert();

-- ============================================================
-- 12. TRIGGER: 取消預約時釋放時段
-- ============================================================

CREATE OR REPLACE FUNCTION public.handle_booking_cancel()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.status = 'cancelled' AND OLD.status != 'cancelled' THEN
    UPDATE public.available_slots
    SET is_booked = FALSE
    WHERE id = NEW.slot_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER booking_cancel_release
  AFTER UPDATE ON public.bookings
  FOR EACH ROW
  EXECUTE FUNCTION handle_booking_cancel();

-- ============================================================
-- 13. TRIGGER: 新建使用者時自動建立 profile
-- ============================================================

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, role)
  VALUES (NEW.id, 'client');
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ============================================================
-- 14. TRIGGER: 更新顧問平均評分
-- ============================================================

CREATE OR REPLACE FUNCTION public.update_consultant_rating()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE public.consultants
    SET rating_avg = (
      SELECT AVG(rating)::NUMERIC(2,1) FROM public.reviews WHERE consultant_id = NEW.consultant_id
    ),
    total_reviews = (
      SELECT COUNT(*) FROM public.reviews WHERE consultant_id = NEW.consultant_id
    )
    WHERE id = NEW.consultant_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER review_update_rating
  AFTER INSERT ON public.reviews
  FOR EACH ROW
  EXECUTE FUNCTION update_consultant_rating();

-- ============================================================
-- 15. ROW LEVEL SECURITY (RLS)
-- ============================================================

-- Enable RLS on all tables
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.consultants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.available_slots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.intake_forms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.consultation_notes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.schedule_settings ENABLE ROW LEVEL SECURITY;

-- ---------- PROFILES ----------
CREATE POLICY "profiles_view_own" ON public.profiles FOR SELECT USING (auth.uid() = id);
CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE USING (auth.uid() = id);

-- ---------- CONSULTANTS ----------
-- 所有人可查看活躍顧問
CREATE POLICY "consultants_view_all" ON public.consultants FOR SELECT USING (is_active = TRUE);
-- 僅擁有者可管理自己的顧問資料
CREATE POLICY "consultants_update_owner" ON public.consultants FOR UPDATE USING (auth.uid() = owner_id);

-- ---------- AVAILABLE_SLOTS ----------
-- 所有人可查看時段（客戶需要查看空檔）
CREATE POLICY "slots_view_all" ON public.available_slots FOR SELECT USING (TRUE);
-- 僅顧問可新增時段
CREATE POLICY "slots_insert_owner" ON public.available_slots FOR INSERT WITH CHECK (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);
-- 僅顧問可更新時段
CREATE POLICY "slots_update_owner" ON public.available_slots FOR UPDATE USING (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);
-- 僅顧問可刪除時段
CREATE POLICY "slots_delete_owner" ON public.available_slots FOR DELETE USING (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);

-- ---------- BOOKINGS ----------
-- 客戶可查看自己的預約
CREATE POLICY "bookings_view_own" ON public.bookings FOR SELECT USING (auth.uid() = client_id);
-- 顧問可查看指派給自己的預約
CREATE POLICY "bookings_view_consultant" ON public.bookings FOR SELECT USING (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);
-- 客戶可新增預約
CREATE POLICY "bookings_insert_own" ON public.bookings FOR INSERT WITH CHECK (auth.uid() = client_id);
-- 客戶可更新自己的預約（如取消）
CREATE POLICY "bookings_update_own" ON public.bookings FOR UPDATE USING (auth.uid() = client_id);
-- 顧問可更新指派給自己的預約（如確認、完成）
CREATE POLICY "bookings_update_consultant" ON public.bookings FOR UPDATE USING (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);
-- 客戶可刪除自己的預約
CREATE POLICY "bookings_delete_own" ON public.bookings FOR DELETE USING (auth.uid() = client_id);

-- ---------- INTAKE_FORMS ----------
-- 客戶可查看自己提交的問卷
CREATE POLICY "intake_view_own" ON public.intake_forms FOR SELECT USING (auth.uid() = client_id);
-- 顧問可查看指派給自己的問卷
CREATE POLICY "intake_view_consultant" ON public.intake_forms FOR SELECT USING (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);
-- 客戶可新增問卷
CREATE POLICY "intake_insert_own" ON public.intake_forms FOR INSERT WITH CHECK (auth.uid() = client_id);
-- 客戶可更新自己提交的問卷
CREATE POLICY "intake_update_own" ON public.intake_forms FOR UPDATE USING (auth.uid() = client_id);
-- 顧問可更新指派給自己的問卷（補充意見）
CREATE POLICY "intake_update_consultant" ON public.intake_forms FOR UPDATE USING (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);

-- ---------- CONSULTATION_NOTES ----------
-- 顧問可查看指派給自己的筆記
CREATE POLICY "notes_view_consultant" ON public.consultation_notes FOR SELECT USING (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);
-- 客戶可查看自己預約的筆記
CREATE POLICY "notes_view_client" ON public.consultation_notes FOR SELECT USING (
  EXISTS (SELECT 1 FROM public.bookings WHERE id = booking_id AND client_id = auth.uid())
);
-- 顧問可新增筆記
CREATE POLICY "notes_insert_consultant" ON public.consultation_notes FOR INSERT WITH CHECK (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);
-- 顧問可更新自己的筆記
CREATE POLICY "notes_update_consultant" ON public.consultation_notes FOR UPDATE USING (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);

-- ---------- REVIEWS ----------
-- 所有人可查看公開評價
CREATE POLICY "reviews_view_all" ON public.reviews FOR SELECT USING (is_public = TRUE);
-- 客戶只能評價自己已完成的預約
CREATE POLICY "reviews_insert_own" ON public.reviews FOR INSERT WITH CHECK (
  auth.uid() = client_id
  AND EXISTS (SELECT 1 FROM public.bookings WHERE id = booking_id AND client_id = auth.uid() AND status = 'completed')
);
-- 客戶可更新自己的評價
CREATE POLICY "reviews_update_own" ON public.reviews FOR UPDATE USING (auth.uid() = client_id);

-- ---------- SCHEDULE_SETTINGS ----------
-- 所有人可查看排程設定（客戶需要知道顧問的工作時間）
CREATE POLICY "schedule_view_all" ON public.schedule_settings FOR SELECT USING (TRUE);
-- 僅顧問可管理自己的排程
CREATE POLICY "schedule_insert_owner" ON public.schedule_settings FOR INSERT WITH CHECK (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);
CREATE POLICY "schedule_update_owner" ON public.schedule_settings FOR UPDATE USING (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);
CREATE POLICY "schedule_delete_owner" ON public.schedule_settings FOR DELETE USING (
  EXISTS (SELECT 1 FROM public.consultants WHERE id = consultant_id AND owner_id = auth.uid())
);
