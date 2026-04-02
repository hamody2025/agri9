-- ═══════════════════════════════════════════════════
--  AgriHire — Schema Update (run after initial schema)
--  Adds missing columns for employer dashboard & jobs
-- ═══════════════════════════════════════════════════

-- employer_profiles extra columns
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS farm_name text;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS abn text;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS phone text;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS contact_name text;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS contact_email text;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS state text;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS suburb text;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS postcode text;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS address text;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS about text;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS farm_types text[];
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS dairy_types text[];
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();

-- jobs table
CREATE TABLE IF NOT EXISTS jobs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employer_id uuid REFERENCES profiles(id) ON DELETE CASCADE,
  title text NOT NULL,
  description text,
  pay_min numeric,
  pay_max numeric,
  employment_type text DEFAULT 'full_time',
  accommodation text DEFAULT 'none',
  eligible_visas text[],
  eligible_88_day boolean DEFAULT true,
  target_location text DEFAULT 'inside',
  location text,
  status text DEFAULT 'active',
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- RLS for jobs
ALTER TABLE jobs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Employers manage own jobs" ON jobs;
DROP POLICY IF EXISTS "Workers view active jobs" ON jobs;
CREATE POLICY "Employers manage own jobs" ON jobs
  USING (auth.uid() = employer_id)
  WITH CHECK (auth.uid() = employer_id);
CREATE POLICY "Workers view active jobs" ON jobs
  FOR SELECT USING (status = 'active');

-- RLS for employer_profiles
ALTER TABLE employer_profiles ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Employers manage own profile" ON employer_profiles;
DROP POLICY IF EXISTS "Workers view employer profiles" ON employer_profiles;
CREATE POLICY "Employers manage own profile" ON employer_profiles
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);
CREATE POLICY "Workers view employer profiles" ON employer_profiles
  FOR SELECT USING (true);

SELECT 'Schema updated successfully ✅' as status;

-- ═══════════════════════════════════════════════
-- AgriHire Schema Update 2 — All new features
-- Run AFTER the first schema update
-- ═══════════════════════════════════════════════

-- Volunteer jobs table
CREATE TABLE IF NOT EXISTS volunteer_jobs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employer_id uuid REFERENCES profiles(id) ON DELETE CASCADE,
  title text NOT NULL,
  farm_name text,
  farm_type text,
  state text,
  location text,
  description text,
  hours_per_day int,
  days_per_week int,
  duration text,
  accommodation bool DEFAULT true,
  meals bool DEFAULT true,
  allowance bool DEFAULT false,
  allowance_amount numeric,
  experience_letter bool DEFAULT true,
  eligible_visas text[],
  is_88_day bool DEFAULT true,
  status text DEFAULT 'active',
  created_at timestamptz DEFAULT now()
);

-- Worker visa details (extended)
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS visa_subclass text;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS visa_expiry date;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS work_rights text;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS is_88_day bool DEFAULT false;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS volunteer_available bool DEFAULT false;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS nationality text;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS driver_licence text[];
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS languages jsonb;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS primary_role text;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS experience_years int;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS skills text[];
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS availability text DEFAULT 'immediate';
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS lat numeric;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS lng numeric;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS suburb text;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS state text;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS postcode text;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS rating numeric DEFAULT 0;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS rating_count int DEFAULT 0;
ALTER TABLE worker_profiles ADD COLUMN IF NOT EXISTS is_verified bool DEFAULT false;

-- Employer profiles extended
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS subscription_plan text DEFAULT 'free';
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS subscription_expires date;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS lat numeric;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS lng numeric;
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS dairy_types text[];
ALTER TABLE employer_profiles ADD COLUMN IF NOT EXISTS accommodation_photos text[];

-- Jobs extended
ALTER TABLE jobs ADD COLUMN IF NOT EXISTS is_volunteer bool DEFAULT false;
ALTER TABLE jobs ADD COLUMN IF NOT EXISTS status text DEFAULT 'active';

-- AI advisor conversation history
CREATE TABLE IF NOT EXISTS advisor_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employer_id uuid REFERENCES profiles(id) ON DELETE CASCADE,
  question text,
  answer text,
  created_at timestamptz DEFAULT now()
);

-- Saved HR documents
CREATE TABLE IF NOT EXISTS hr_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employer_id uuid REFERENCES profiles(id) ON DELETE CASCADE,
  doc_type text,
  title text,
  content text,
  created_at timestamptz DEFAULT now()
);

-- RLS for new tables
ALTER TABLE volunteer_jobs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Employers manage volunteer jobs" ON volunteer_jobs;
DROP POLICY IF EXISTS "Workers view volunteer jobs" ON volunteer_jobs;
CREATE POLICY "Employers manage volunteer jobs" ON volunteer_jobs
  USING (auth.uid() = employer_id) WITH CHECK (auth.uid() = employer_id);
CREATE POLICY "Workers view volunteer jobs" ON volunteer_jobs
  FOR SELECT USING (status = 'active');

ALTER TABLE advisor_history ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Employers manage advisor history" ON advisor_history;
CREATE POLICY "Employers manage advisor history" ON advisor_history
  USING (auth.uid() = employer_id) WITH CHECK (auth.uid() = employer_id);

ALTER TABLE hr_documents ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Employers manage HR docs" ON hr_documents;
CREATE POLICY "Employers manage HR docs" ON hr_documents
  USING (auth.uid() = employer_id) WITH CHECK (auth.uid() = employer_id);

SELECT 'Schema Update 2 applied successfully ✅' as status;
