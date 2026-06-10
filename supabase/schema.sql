-- RCoin Mining Platform - Complete Database Schema
-- Run this in Supabase SQL Editor

-- Enable extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================
-- ENUMS
-- ============================================================
CREATE TYPE user_status AS ENUM ('active', 'suspended', 'banned', 'flagged');
CREATE TYPE mining_status AS ENUM ('active', 'paused', 'stopped');
CREATE TYPE notification_type AS ENUM (
  'referral_registered', 'referral_qualified', 'mining_paused',
  'mining_resumed', 'daily_reward', 'announcement', 'reward_claimed',
  'achievement', 'withdrawal', 'system'
);
CREATE TYPE withdrawal_status AS ENUM ('pending', 'processing', 'completed', 'rejected', 'cancelled');
CREATE TYPE task_type AS ENUM (
  'invite_friends', 'daily_login', 'complete_profile', 'join_community',
  'follow_social', 'watch_video', 'promotional', 'custom'
);
CREATE TYPE event_type AS ENUM ('double_mining', 'referral_boost', 'daily_reward_boost', 'custom');
CREATE TYPE announcement_type AS ENUM ('news', 'update', 'maintenance', 'event');

-- ============================================================
-- SYSTEM SETTINGS (singleton-style config)
-- ============================================================
CREATE TABLE system_settings (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  base_mining_rate DECIMAL(12, 6) NOT NULL DEFAULT 1.0,
  mining_cap DECIMAL(12, 6) NOT NULL DEFAULT 100.0,
  new_user_bonus DECIMAL(12, 2) NOT NULL DEFAULT 100.0,
  referral_level1_rate DECIMAL(12, 6) NOT NULL DEFAULT 0.1,
  referral_level2_rate DECIMAL(12, 6) NOT NULL DEFAULT 0.05,
  referral_qualification_min DECIMAL(12, 2) NOT NULL DEFAULT 10.0,
  total_supply BIGINT NOT NULL DEFAULT 100000000000,
  total_mined DECIMAL(18, 6) NOT NULL DEFAULT 0,
  mining_enabled BOOLEAN NOT NULL DEFAULT true,
  withdrawals_enabled BOOLEAN NOT NULL DEFAULT false,
  min_withdrawal DECIMAL(12, 2) NOT NULL DEFAULT 1000.0,
  withdrawal_fee_percent DECIMAL(5, 2) NOT NULL DEFAULT 2.0,
  daily_login_hours INTEGER NOT NULL DEFAULT 24,
  current_halving_stage INTEGER NOT NULL DEFAULT 0,
  halving_multiplier DECIMAL(5, 4) NOT NULL DEFAULT 1.0,
  captcha_site_key TEXT,
  maintenance_mode BOOLEAN NOT NULL DEFAULT false,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_by UUID REFERENCES auth.users(id)
);

INSERT INTO system_settings (id) VALUES (uuid_generate_v4());

-- ============================================================
-- HALVING STAGES
-- ============================================================
CREATE TABLE halving_stages (
  id SERIAL PRIMARY KEY,
  stage INTEGER NOT NULL UNIQUE,
  name TEXT NOT NULL,
  mined_threshold BIGINT NOT NULL,
  reward_multiplier DECIMAL(5, 4) NOT NULL,
  description TEXT
);

INSERT INTO halving_stages (stage, name, mined_threshold, reward_multiplier, description) VALUES
  (0, 'Genesis', 0, 1.0, 'Full mining rewards'),
  (1, 'First Halving', 25000000000, 0.5, '25B mined - 50% reduction'),
  (2, 'Second Halving', 50000000000, 0.25, '50B mined - 50% reduction'),
  (3, 'Third Halving', 75000000000, 0.125, '75B mined - 50% reduction'),
  (4, 'Final Stage', 100000000000, 0.0, '100B mined - Mining stopped');

-- ============================================================
-- PROFILES (extends auth.users)
-- ============================================================
CREATE TABLE profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL,
  username TEXT NOT NULL UNIQUE,
  email TEXT NOT NULL UNIQUE,
  avatar_url TEXT,
  referral_code TEXT NOT NULL UNIQUE,
  referred_by UUID REFERENCES profiles(id),
  balance DECIMAL(18, 6) NOT NULL DEFAULT 0,
  total_mined DECIMAL(18, 6) NOT NULL DEFAULT 0,
  lifetime_earnings DECIMAL(18, 6) NOT NULL DEFAULT 0,
  mining_rate DECIMAL(12, 6) NOT NULL DEFAULT 1.0,
  mining_status mining_status NOT NULL DEFAULT 'paused',
  user_status user_status NOT NULL DEFAULT 'active',
  email_verified BOOLEAN NOT NULL DEFAULT false,
  last_login TIMESTAMPTZ,
  last_mining_calc TIMESTAMPTZ DEFAULT NOW(),
  daily_streak INTEGER NOT NULL DEFAULT 0,
  last_daily_reward TIMESTAMPTZ,
  is_admin BOOLEAN NOT NULL DEFAULT false,
  profile_complete BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_profiles_username ON profiles(username);
CREATE INDEX idx_profiles_referral_code ON profiles(referral_code);
CREATE INDEX idx_profiles_referred_by ON profiles(referred_by);
CREATE INDEX idx_profiles_balance ON profiles(balance DESC);
CREATE INDEX idx_profiles_mining_rate ON profiles(mining_rate DESC);

-- ============================================================
-- REFERRALS
-- ============================================================
CREATE TABLE referrals (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  referrer_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  referred_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  level INTEGER NOT NULL CHECK (level IN (1, 2)),
  is_qualified BOOLEAN NOT NULL DEFAULT false,
  qualified_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(referrer_id, referred_id)
);

CREATE INDEX idx_referrals_referrer ON referrals(referrer_id);
CREATE INDEX idx_referrals_referred ON referrals(referred_id);
CREATE INDEX idx_referrals_qualified ON referrals(is_qualified);

-- ============================================================
-- REFERRAL REWARDS
-- ============================================================
CREATE TABLE referral_rewards (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  referral_id UUID NOT NULL REFERENCES referrals(id) ON DELETE CASCADE,
  amount DECIMAL(12, 6) NOT NULL,
  rate_bonus DECIMAL(12, 6) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- MINING RECORDS & SESSIONS
-- ============================================================
CREATE TABLE mining_sessions (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ended_at TIMESTAMPTZ,
  rate_at_start DECIMAL(12, 6) NOT NULL,
  status mining_status NOT NULL DEFAULT 'active',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_mining_sessions_user ON mining_sessions(user_id);

CREATE TABLE mining_records (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  amount DECIMAL(18, 6) NOT NULL,
  rate DECIMAL(12, 6) NOT NULL,
  period_start TIMESTAMPTZ NOT NULL,
  period_end TIMESTAMPTZ NOT NULL,
  halving_multiplier DECIMAL(5, 4) NOT NULL DEFAULT 1.0,
  event_multiplier DECIMAL(5, 4) NOT NULL DEFAULT 1.0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_mining_records_user ON mining_records(user_id);
CREATE INDEX idx_mining_records_created ON mining_records(created_at DESC);

CREATE TABLE mining_transactions (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  amount DECIMAL(18, 6) NOT NULL,
  type TEXT NOT NULL CHECK (type IN ('mine', 'bonus', 'referral', 'task', 'achievement', 'daily', 'event', 'admin', 'withdrawal')),
  description TEXT,
  balance_after DECIMAL(18, 6) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_mining_transactions_user ON mining_transactions(user_id);
CREATE INDEX idx_mining_transactions_created ON mining_transactions(created_at DESC);

-- ============================================================
-- DAILY REWARDS
-- ============================================================
CREATE TABLE daily_reward_config (
  id SERIAL PRIMARY KEY,
  day_number INTEGER NOT NULL UNIQUE,
  reward_amount DECIMAL(12, 2) NOT NULL,
  is_bonus_day BOOLEAN NOT NULL DEFAULT false,
  enabled BOOLEAN NOT NULL DEFAULT true
);

INSERT INTO daily_reward_config (day_number, reward_amount, is_bonus_day) VALUES
  (1, 5, false), (2, 10, false), (3, 15, false),
  (4, 20, false), (5, 25, false), (6, 30, false), (7, 100, true);

CREATE TABLE daily_rewards (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  day_number INTEGER NOT NULL,
  amount DECIMAL(12, 2) NOT NULL,
  streak INTEGER NOT NULL,
  claimed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_daily_rewards_user ON daily_rewards(user_id);

-- ============================================================
-- ACHIEVEMENTS
-- ============================================================
CREATE TABLE achievements (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  slug TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  description TEXT NOT NULL,
  icon TEXT NOT NULL DEFAULT '🏆',
  bonus_amount DECIMAL(12, 2) NOT NULL DEFAULT 0,
  requirement_type TEXT NOT NULL,
  requirement_value INTEGER NOT NULL DEFAULT 1,
  enabled BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO achievements (slug, name, description, icon, bonus_amount, requirement_type, requirement_value) VALUES
  ('first_mine', 'First Mine', 'Mine your first RCoin', '⛏️', 10, 'total_mined', 1),
  ('first_referral', 'First Referral', 'Refer your first friend', '👥', 25, 'referrals', 1),
  ('ten_referrals', 'Network Builder', 'Refer 10 friends', '🌐', 100, 'referrals', 10),
  ('hundred_referrals', 'Referral Master', 'Refer 100 friends', '👑', 1000, 'referrals', 100),
  ('streak_7', 'Week Warrior', '7-day login streak', '🔥', 50, 'streak', 7),
  ('streak_30', 'Monthly Champion', '30-day login streak', '💎', 500, 'streak', 30),
  ('top_miner', 'Top Miner', 'Reach max mining rate', '⚡', 200, 'mining_rate', 100);

CREATE TABLE user_achievements (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  achievement_id UUID NOT NULL REFERENCES achievements(id) ON DELETE CASCADE,
  unlocked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(user_id, achievement_id)
);

-- ============================================================
-- TASKS
-- ============================================================
CREATE TABLE tasks (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  title TEXT NOT NULL,
  description TEXT,
  task_type task_type NOT NULL DEFAULT 'custom',
  reward_amount DECIMAL(12, 2) NOT NULL DEFAULT 0,
  external_url TEXT,
  enabled BOOLEAN NOT NULL DEFAULT true,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO tasks (title, description, task_type, reward_amount, sort_order) VALUES
  ('Invite Friends', 'Invite 3 friends to join RCoin', 'invite_friends', 50, 1),
  ('Daily Login', 'Log in today', 'daily_login', 5, 2),
  ('Complete Profile', 'Upload avatar and complete your profile', 'complete_profile', 25, 3),
  ('Join Community', 'Join our Discord community', 'join_community', 15, 4),
  ('Follow Social', 'Follow us on social media', 'follow_social', 10, 5),
  ('Watch Video', 'Watch the intro video', 'watch_video', 20, 6);

CREATE TABLE task_completions (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  task_id UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  reward_claimed DECIMAL(12, 2) NOT NULL,
  completed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(user_id, task_id)
);

-- ============================================================
-- NOTIFICATIONS
-- ============================================================
CREATE TABLE notifications (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  type notification_type NOT NULL,
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  is_read BOOLEAN NOT NULL DEFAULT false,
  metadata JSONB DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_notifications_user ON notifications(user_id);
CREATE INDEX idx_notifications_unread ON notifications(user_id, is_read) WHERE is_read = false;

-- ============================================================
-- ANNOUNCEMENTS
-- ============================================================
CREATE TABLE announcements (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  title TEXT NOT NULL,
  content TEXT NOT NULL,
  type announcement_type NOT NULL DEFAULT 'news',
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_by UUID REFERENCES profiles(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- REWARDS (Rewards Center - future)
-- ============================================================
CREATE TABLE rewards (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name TEXT NOT NULL,
  description TEXT,
  cost DECIMAL(12, 2) NOT NULL,
  image_url TEXT,
  category TEXT NOT NULL DEFAULT 'general',
  stock INTEGER,
  enabled BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- WITHDRAWALS
-- ============================================================
CREATE TABLE withdrawals (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  amount DECIMAL(18, 6) NOT NULL,
  fee DECIMAL(18, 6) NOT NULL DEFAULT 0,
  net_amount DECIMAL(18, 6) NOT NULL,
  method TEXT NOT NULL,
  status withdrawal_status NOT NULL DEFAULT 'pending',
  notes TEXT,
  processed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_withdrawals_user ON withdrawals(user_id);
CREATE INDEX idx_withdrawals_status ON withdrawals(status);

-- ============================================================
-- EVENTS
-- ============================================================
CREATE TABLE events (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name TEXT NOT NULL,
  description TEXT,
  event_type event_type NOT NULL,
  multiplier DECIMAL(5, 2) NOT NULL DEFAULT 1.0,
  starts_at TIMESTAMPTZ NOT NULL,
  ends_at TIMESTAMPTZ NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT false,
  created_by UUID REFERENCES profiles(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- SECURITY & ANTI-CHEAT
-- ============================================================
CREATE TABLE device_tracking (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
  device_fingerprint TEXT NOT NULL,
  browser_fingerprint TEXT,
  user_agent TEXT,
  first_seen TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  last_seen TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  is_blocked BOOLEAN NOT NULL DEFAULT false
);

CREATE INDEX idx_device_fingerprint ON device_tracking(device_fingerprint);
CREATE UNIQUE INDEX idx_device_user ON device_tracking(device_fingerprint, user_id);

CREATE TABLE ip_tracking (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
  ip_address INET NOT NULL,
  action TEXT NOT NULL,
  is_suspicious BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_ip_tracking_user ON ip_tracking(user_id);
CREATE INDEX idx_ip_tracking_ip ON ip_tracking(ip_address);

CREATE TABLE activity_logs (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
  action TEXT NOT NULL,
  details JSONB DEFAULT '{}',
  ip_address INET,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_activity_logs_user ON activity_logs(user_id);
CREATE INDEX idx_activity_logs_created ON activity_logs(created_at DESC);

CREATE TABLE admin_logs (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  admin_id UUID NOT NULL REFERENCES profiles(id),
  action TEXT NOT NULL,
  target_user_id UUID REFERENCES profiles(id),
  details JSONB DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- WITHDRAWAL METHODS
-- ============================================================
CREATE TABLE withdrawal_methods (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name TEXT NOT NULL,
  description TEXT,
  enabled BOOLEAN NOT NULL DEFAULT false,
  min_amount DECIMAL(12, 2) NOT NULL DEFAULT 1000,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO withdrawal_methods (name, description, enabled) VALUES
  ('Bank Transfer', 'Direct bank transfer', false),
  ('PayPal', 'PayPal payment', false),
  ('Gift Card', 'Digital gift card', false);
