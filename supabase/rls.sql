-- RCoin Mining Platform - Row Level Security Policies

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE referrals ENABLE ROW LEVEL SECURITY;
ALTER TABLE referral_rewards ENABLE ROW LEVEL SECURITY;
ALTER TABLE mining_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE mining_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE mining_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE daily_rewards ENABLE ROW LEVEL SECURITY;
ALTER TABLE achievements ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_achievements ENABLE ROW LEVEL SECURITY;
ALTER TABLE tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE task_completions ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE rewards ENABLE ROW LEVEL SECURITY;
ALTER TABLE withdrawals ENABLE ROW LEVEL SECURITY;
ALTER TABLE events ENABLE ROW LEVEL SECURITY;
ALTER TABLE system_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE halving_stages ENABLE ROW LEVEL SECURITY;
ALTER TABLE daily_reward_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_tracking ENABLE ROW LEVEL SECURITY;
ALTER TABLE ip_tracking ENABLE ROW LEVEL SECURITY;
ALTER TABLE activity_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE admin_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE withdrawal_methods ENABLE ROW LEVEL SECURITY;

-- Helper: check if user is admin
CREATE OR REPLACE FUNCTION is_admin()
RETURNS BOOLEAN AS $$
BEGIN
  RETURN EXISTS (
    SELECT 1 FROM profiles
    WHERE id = auth.uid() AND is_admin = true AND user_status = 'active'
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- PROFILES
CREATE POLICY "Users can view own profile" ON profiles
  FOR SELECT USING (auth.uid() = id);

CREATE POLICY "Users can view public profile fields" ON profiles
  FOR SELECT USING (true);

CREATE POLICY "Users can update own profile" ON profiles
  FOR UPDATE USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id AND is_admin = (SELECT is_admin FROM profiles WHERE id = auth.uid()));

CREATE POLICY "Admins can manage all profiles" ON profiles
  FOR ALL USING (is_admin());

-- REFERRALS
CREATE POLICY "Users can view own referrals" ON referrals
  FOR SELECT USING (auth.uid() = referrer_id OR auth.uid() = referred_id);

CREATE POLICY "Admins can manage referrals" ON referrals
  FOR ALL USING (is_admin());

-- MINING RECORDS
CREATE POLICY "Users can view own mining records" ON mining_records
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Admins can view all mining records" ON mining_records
  FOR SELECT USING (is_admin());

-- MINING TRANSACTIONS
CREATE POLICY "Users can view own transactions" ON mining_transactions
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Admins can view all transactions" ON mining_transactions
  FOR SELECT USING (is_admin());

-- MINING SESSIONS
CREATE POLICY "Users can view own sessions" ON mining_sessions
  FOR SELECT USING (auth.uid() = user_id);

-- DAILY REWARDS
CREATE POLICY "Users can view own daily rewards" ON daily_rewards
  FOR SELECT USING (auth.uid() = user_id);

-- ACHIEVEMENTS (public read)
CREATE POLICY "Anyone can view achievements" ON achievements
  FOR SELECT USING (enabled = true);

CREATE POLICY "Admins manage achievements" ON achievements
  FOR ALL USING (is_admin());

-- USER ACHIEVEMENTS
CREATE POLICY "Users can view own achievements" ON user_achievements
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can view others achievements" ON user_achievements
  FOR SELECT USING (true);

-- TASKS (public read enabled tasks)
CREATE POLICY "Anyone can view enabled tasks" ON tasks
  FOR SELECT USING (enabled = true);

CREATE POLICY "Admins manage tasks" ON tasks
  FOR ALL USING (is_admin());

-- TASK COMPLETIONS
CREATE POLICY "Users can view own completions" ON task_completions
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own completions" ON task_completions
  FOR INSERT WITH CHECK (auth.uid() = user_id);

-- NOTIFICATIONS
CREATE POLICY "Users can view own notifications" ON notifications
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can update own notifications" ON notifications
  FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Users can delete own notifications" ON notifications
  FOR DELETE USING (auth.uid() = user_id);

-- ANNOUNCEMENTS (public read active)
CREATE POLICY "Anyone can view active announcements" ON announcements
  FOR SELECT USING (is_active = true);

CREATE POLICY "Admins manage announcements" ON announcements
  FOR ALL USING (is_admin());

-- REWARDS
CREATE POLICY "Anyone can view enabled rewards" ON rewards
  FOR SELECT USING (enabled = true);

CREATE POLICY "Admins manage rewards" ON rewards
  FOR ALL USING (is_admin());

-- WITHDRAWALS
CREATE POLICY "Users can view own withdrawals" ON withdrawals
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can create withdrawals" ON withdrawals
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Admins manage withdrawals" ON withdrawals
  FOR ALL USING (is_admin());

-- EVENTS (public read active)
CREATE POLICY "Anyone can view active events" ON events
  FOR SELECT USING (is_active = true);

CREATE POLICY "Admins manage events" ON events
  FOR ALL USING (is_admin());

-- SYSTEM SETTINGS (public read, admin write)
CREATE POLICY "Anyone can read system settings" ON system_settings
  FOR SELECT USING (true);

CREATE POLICY "Admins can update settings" ON system_settings
  FOR UPDATE USING (is_admin());

-- HALVING STAGES (public read)
CREATE POLICY "Anyone can view halving stages" ON halving_stages
  FOR SELECT USING (true);

CREATE POLICY "Admins manage halving" ON halving_stages
  FOR ALL USING (is_admin());

-- DAILY REWARD CONFIG
CREATE POLICY "Anyone can view daily config" ON daily_reward_config
  FOR SELECT USING (enabled = true);

CREATE POLICY "Admins manage daily config" ON daily_reward_config
  FOR ALL USING (is_admin());

-- DEVICE TRACKING
CREATE POLICY "Users can view own devices" ON device_tracking
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert device" ON device_tracking
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Admins manage devices" ON device_tracking
  FOR ALL USING (is_admin());

-- ACTIVITY LOGS
CREATE POLICY "Users can view own activity" ON activity_logs
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Admins view all activity" ON activity_logs
  FOR SELECT USING (is_admin());

-- ADMIN LOGS
CREATE POLICY "Admins view admin logs" ON admin_logs
  FOR SELECT USING (is_admin());

CREATE POLICY "Admins insert admin logs" ON admin_logs
  FOR INSERT WITH CHECK (is_admin());

-- WITHDRAWAL METHODS
CREATE POLICY "Anyone can view withdrawal methods" ON withdrawal_methods
  FOR SELECT USING (true);

CREATE POLICY "Admins manage withdrawal methods" ON withdrawal_methods
  FOR ALL USING (is_admin());

-- Leaderboard views (public aggregate data)
CREATE OR REPLACE VIEW leaderboard_richest AS
SELECT
  ROW_NUMBER() OVER (ORDER BY balance DESC) as rank,
  id, username, avatar_url, balance, total_mined, created_at
FROM profiles
WHERE user_status = 'active' AND email_verified = true
ORDER BY balance DESC
LIMIT 100;

CREATE OR REPLACE VIEW leaderboard_miners AS
SELECT
  ROW_NUMBER() OVER (ORDER BY mining_rate DESC) as rank,
  id, username, avatar_url, mining_rate, total_mined
FROM profiles
WHERE user_status = 'active' AND email_verified = true
ORDER BY mining_rate DESC
LIMIT 100;

CREATE OR REPLACE VIEW leaderboard_referrals AS
SELECT
  p.id, p.username, p.avatar_url,
  COUNT(r.id) as referral_count,
  ROW_NUMBER() OVER (ORDER BY COUNT(r.id) DESC) as rank
FROM profiles p
LEFT JOIN referrals r ON r.referrer_id = p.id AND r.level = 1
WHERE p.user_status = 'active'
GROUP BY p.id, p.username, p.avatar_url
ORDER BY referral_count DESC
LIMIT 100;

GRANT SELECT ON leaderboard_richest TO authenticated, anon;
GRANT SELECT ON leaderboard_miners TO authenticated, anon;
GRANT SELECT ON leaderboard_referrals TO authenticated, anon;
