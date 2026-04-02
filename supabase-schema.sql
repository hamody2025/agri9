-- ═══════════════════════════════════════════════════════════
--  AgriHire Australia — Supabase Database Schema
--  Run this in: Supabase Dashboard → SQL Editor → New Query
-- ═══════════════════════════════════════════════════════════

-- ── Enable UUID extension ───────────────────────────────────
create extension if not exists "uuid-ossp";

-- ══════════════════════════════
--  PROFILES (extends auth.users)
-- ══════════════════════════════
create table public.profiles (
  id              uuid references auth.users(id) on delete cascade primary key,
  email           text not null,
  full_name       text,
  role            text not null check (role in ('worker','employer')),
  avatar_url      text,
  phone           text,            -- hidden until unlocked ($10)
  whatsapp        text,            -- hidden until unlocked
  profile_complete boolean default false,
  active          boolean default true,
  created_at      timestamptz default now(),
  updated_at      timestamptz default now()
);

-- ══════════════════════════════
--  WORKER PROFILES
-- ══════════════════════════════
create table public.worker_profiles (
  id              uuid references auth.users(id) on delete cascade primary key,
  full_name       text,
  headline        text,            -- "Dairy Hand · 4 yrs exp"
  about           text,
  location        text,
  state           text,
  postcode        text,
  lat             numeric(10,7),
  lng             numeric(10,7),
  availability    text default 'open' check (availability in ('ready','open','unavailable')),
  visa_type       text,            -- '417','462','482','494','pr','citizen'
  visa_expiry     date,
  vevo_verified   boolean default false,
  days_88         integer default 0,
  days_88_target  integer default 88,
  has_accommodation boolean default false,
  looking_accomm  boolean default true,
  skills          text[],          -- ['dairy','livestock','machinery']
  employment_types text[],         -- ['fulltime','casual']
  min_pay_hourly  numeric(8,2),
  is_public       boolean default true,
  created_at      timestamptz default now(),
  updated_at      timestamptz default now()
);

-- ══════════════════════════════
--  WORK EXPERIENCE
-- ══════════════════════════════
create table public.work_experience (
  id          uuid default uuid_generate_v4() primary key,
  worker_id   uuid references auth.users(id) on delete cascade,
  job_title   text not null,
  farm_name   text not null,
  location    text,
  start_date  date,
  end_date    date,             -- null = current
  description text,
  skills      text[],
  created_at  timestamptz default now()
);

-- ══════════════════════════════
--  CERTIFICATIONS
-- ══════════════════════════════
create table public.certifications (
  id          uuid default uuid_generate_v4() primary key,
  worker_id   uuid references auth.users(id) on delete cascade,
  name        text not null,
  issuer      text,
  issue_date  date,
  expiry_date date,
  cert_url    text,
  created_at  timestamptz default now()
);

-- ══════════════════════════════
--  EMPLOYER PROFILES
-- ══════════════════════════════
create table public.employer_profiles (
  id              uuid references auth.users(id) on delete cascade primary key,
  farm_name       text not null,
  abn             text,
  farm_type       text[],          -- ['dairy','livestock','crops']
  description     text,
  address         text,
  state           text,
  postcode        text,
  lat             numeric(10,7),
  lng             numeric(10,7),
  accommodation   boolean default false,
  accomm_details  text,
  contact_name    text,
  website         text,
  logo_url        text,
  plan            text default 'free' check (plan in ('free','single','monthly','quarterly','annual')),
  job_slots       integer default 0,
  plan_expires_at timestamptz,
  created_at      timestamptz default now(),
  updated_at      timestamptz default now()
);

-- ══════════════════════════════
--  JOBS
-- ══════════════════════════════
create table public.jobs (
  id              uuid default uuid_generate_v4() primary key,
  employer_id     uuid references auth.users(id) on delete cascade,
  farm_name       text not null,
  title           text not null,
  description     text,
  category        text,            -- 'dairy','livestock','crops','machinery','general'
  employment_type text not null check (employment_type in ('fulltime','casual','parttime')),
  location        text,
  state           text,
  postcode        text,
  lat             numeric(10,7),
  lng             numeric(10,7),
  pay_type        text,            -- 'hourly','weekly','annual','award'
  pay_min         numeric(10,2),
  pay_max         numeric(10,2),
  pay_display     text,            -- "$25.85/hr"
  accommodation   boolean default false,
  eligible_88day  boolean default false,
  visa_types      text[],          -- ['417','462','pr']
  target_location text check (target_location in ('inside','outside','both')),
  urgency         text default 'normal' check (urgency in ('normal','urgent')),
  status          text default 'active' check (status in ('active','paused','closed','expired')),
  applicant_count integer default 0,
  view_count      integer default 0,
  expires_at      timestamptz default (now() + interval '30 days'),
  created_at      timestamptz default now(),
  updated_at      timestamptz default now()
);

-- ══════════════════════════════
--  APPLICATIONS
-- ══════════════════════════════
create table public.applications (
  id            uuid default uuid_generate_v4() primary key,
  job_id        uuid references public.jobs(id) on delete cascade,
  worker_id     uuid references auth.users(id) on delete cascade,
  employer_id   uuid references auth.users(id),
  status        text default 'new' check (status in ('new','shortlisted','interview','offered','rejected','withdrawn')),
  cover_note    text,
  fee_paid      boolean default false,  -- $1 AUD
  fee_amount    numeric(6,2) default 1.00,
  viewed_at     timestamptz,
  created_at    timestamptz default now(),
  updated_at    timestamptz default now(),
  unique(job_id, worker_id)             -- prevent duplicate applications
);

-- ══════════════════════════════
--  CONTACT UNLOCKS ($10)
-- ══════════════════════════════
create table public.contact_unlocks (
  id            uuid default uuid_generate_v4() primary key,
  employer_id   uuid references auth.users(id) on delete cascade,
  worker_id     uuid references auth.users(id) on delete cascade,
  fee_paid      boolean default false,
  fee_amount    numeric(6,2) default 10.00,
  expires_at    timestamptz default (now() + interval '30 days'),
  created_at    timestamptz default now(),
  unique(employer_id, worker_id)
);

-- ══════════════════════════════
--  SAVED JOBS (workers)
-- ══════════════════════════════
create table public.saved_jobs (
  id         uuid default uuid_generate_v4() primary key,
  worker_id  uuid references auth.users(id) on delete cascade,
  job_id     uuid references public.jobs(id) on delete cascade,
  created_at timestamptz default now(),
  unique(worker_id, job_id)
);

-- ══════════════════════════════
--  SHORTLISTED WORKERS (employers)
-- ══════════════════════════════
create table public.shortlisted_workers (
  id          uuid default uuid_generate_v4() primary key,
  employer_id uuid references auth.users(id) on delete cascade,
  worker_id   uuid references auth.users(id) on delete cascade,
  job_id      uuid references public.jobs(id),
  notes       text,
  created_at  timestamptz default now(),
  unique(employer_id, worker_id)
);

-- ══════════════════════════════
--  NOTIFICATIONS
-- ══════════════════════════════
create table public.notifications (
  id         uuid default uuid_generate_v4() primary key,
  user_id    uuid references auth.users(id) on delete cascade,
  type       text not null,       -- 'new_applicant','profile_unlocked','job_match','application_update'
  title      text,
  body       text,
  link       text,
  read       boolean default false,
  created_at timestamptz default now()
);

-- ══════════════════════════════════════════════
--  ROW LEVEL SECURITY (RLS) POLICIES
-- ══════════════════════════════════════════════

-- Enable RLS on all tables
alter table public.profiles             enable row level security;
alter table public.worker_profiles      enable row level security;
alter table public.work_experience      enable row level security;
alter table public.certifications       enable row level security;
alter table public.employer_profiles    enable row level security;
alter table public.jobs                 enable row level security;
alter table public.applications         enable row level security;
alter table public.contact_unlocks      enable row level security;
alter table public.saved_jobs           enable row level security;
alter table public.shortlisted_workers  enable row level security;
alter table public.notifications        enable row level security;

-- PROFILES: own read/write, others read public info
create policy "profiles_own" on public.profiles
  for all using (auth.uid() = id);
create policy "profiles_read_all" on public.profiles
  for select using (auth.role() = 'authenticated');

-- WORKER PROFILES: public read, own write
create policy "worker_profiles_read" on public.worker_profiles
  for select using (auth.role() = 'authenticated' and is_public = true);
create policy "worker_profiles_own" on public.worker_profiles
  for all using (auth.uid() = id);

-- WORK EXPERIENCE & CERTS: own write, authenticated read
create policy "exp_read" on public.work_experience
  for select using (auth.role() = 'authenticated');
create policy "exp_own" on public.work_experience
  for all using (auth.uid() = worker_id);

create policy "cert_read" on public.certifications
  for select using (auth.role() = 'authenticated');
create policy "cert_own" on public.certifications
  for all using (auth.uid() = worker_id);

-- EMPLOYER PROFILES: authenticated read, own write
create policy "emp_profile_read" on public.employer_profiles
  for select using (auth.role() = 'authenticated');
create policy "emp_profile_own" on public.employer_profiles
  for all using (auth.uid() = id);

-- JOBS: authenticated read, employer write
create policy "jobs_read" on public.jobs
  for select using (auth.role() = 'authenticated');
create policy "jobs_employer_write" on public.jobs
  for all using (auth.uid() = employer_id);

-- APPLICATIONS: worker & employer can see their own
create policy "apps_worker" on public.applications
  for all using (auth.uid() = worker_id);
create policy "apps_employer" on public.applications
  for select using (auth.uid() = employer_id);
create policy "apps_employer_update" on public.applications
  for update using (auth.uid() = employer_id);

-- CONTACT UNLOCKS: employer owns
create policy "unlocks_employer" on public.contact_unlocks
  for all using (auth.uid() = employer_id);
create policy "unlocks_worker_read" on public.contact_unlocks
  for select using (auth.uid() = worker_id);

-- SAVED JOBS & SHORTLISTED: own
create policy "saved_own" on public.saved_jobs
  for all using (auth.uid() = worker_id);
create policy "shortlist_own" on public.shortlisted_workers
  for all using (auth.uid() = employer_id);

-- NOTIFICATIONS: own only
create policy "notif_own" on public.notifications
  for all using (auth.uid() = user_id);

-- ══════════════════════════════
--  AUTO-UPDATE TRIGGERS
-- ══════════════════════════════
create or replace function update_updated_at()
returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

create trigger trg_profiles_updated
  before update on public.profiles
  for each row execute function update_updated_at();

create trigger trg_worker_profiles_updated
  before update on public.worker_profiles
  for each row execute function update_updated_at();

create trigger trg_employer_profiles_updated
  before update on public.employer_profiles
  for each row execute function update_updated_at();

create trigger trg_jobs_updated
  before update on public.jobs
  for each row execute function update_updated_at();

create trigger trg_applications_updated
  before update on public.applications
  for each row execute function update_updated_at();

-- AUTO-CREATE PROFILE after signup
create or replace function handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id, email, full_name, role)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    coalesce(new.raw_user_meta_data->>'role', 'worker')
  );
  return new;
end;
$$ language plpgsql security definer;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();

-- ══════════════════════════════
--  INDEXES for performance
-- ══════════════════════════════
create index idx_jobs_employer    on public.jobs(employer_id);
create index idx_jobs_status      on public.jobs(status);
create index idx_jobs_location    on public.jobs(state, postcode);
create index idx_apps_worker      on public.applications(worker_id);
create index idx_apps_job         on public.applications(job_id);
create index idx_apps_employer    on public.applications(employer_id);
create index idx_worker_location  on public.worker_profiles(state);
create index idx_notif_user       on public.notifications(user_id, read);
