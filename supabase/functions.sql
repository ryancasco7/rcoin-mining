-- RCoin Mining Platform - Database Functions & Triggers

-- Generate unique referral code
CREATE OR REPLACE FUNCTION generate_referral_code()
RETURNS TEXT AS $$
DECLARE
  chars TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  result TEXT := '';
  i INTEGER;
BEGIN
  FOR i IN 1..8 LOOP
    result := result || substr(chars, floor(random() * length(chars) + 1)::int, 1);
  END LOOP;
  RETURN result;
END;
$$ LANGUAGE plpgsql;

-- Get current halving stage based on total mined
CREATE OR REPLACE FUNCTION get_halving_stage(mined_amount DECIMAL)
RETURNS INTEGER AS $$
DECLARE
  stage INTEGER;
BEGIN
  SELECT hs.stage INTO stage
  FROM halving_stages hs
  WHERE hs.mined_threshold <= mined_amount
  ORDER BY hs.mined_threshold DESC
  LIMIT 1;
  RETURN COALESCE(stage, 0);
END;
$$ LANGUAGE plpgsql;

-- Get halving multiplier
CREATE OR REPLACE FUNCTION get_halving_multiplier(mined_amount DECIMAL)
RETURNS DECIMAL AS $$
DECLARE
  multiplier DECIMAL;
BEGIN
  SELECT hs.reward_multiplier INTO multiplier
  FROM halving_stages hs
  WHERE hs.mined_threshold <= mined_amount
  ORDER BY hs.mined_threshold DESC
  LIMIT 1;
  RETURN COALESCE(multiplier, 1.0);
END;
$$ LANGUAGE plpgsql;

-- Get active event multiplier for user
CREATE OR REPLACE FUNCTION get_event_multiplier()
RETURNS DECIMAL AS $$
DECLARE
  mult DECIMAL := 1.0;
BEGIN
  SELECT COALESCE(MAX(multiplier), 1.0) INTO mult
  FROM events
  WHERE is_active = true
    AND starts_at <= NOW()
    AND ends_at >= NOW();
  RETURN mult;
END;
$$ LANGUAGE plpgsql;

-- Calculate user mining rate
CREATE OR REPLACE FUNCTION calculate_mining_rate(p_user_id UUID)
RETURNS DECIMAL AS $$
DECLARE
  settings RECORD;
  l1_count INTEGER;
  l2_count INTEGER;
  base_rate DECIMAL;
  referral_bonus DECIMAL;
  final_rate DECIMAL;
BEGIN
  SELECT * INTO settings FROM system_settings LIMIT 1;

  SELECT COUNT(*) INTO l1_count
  FROM referrals
  WHERE referrer_id = p_user_id AND level = 1 AND is_qualified = true;

  SELECT COUNT(*) INTO l2_count
  FROM referrals
  WHERE referrer_id = p_user_id AND level = 2 AND is_qualified = true;

  base_rate := settings.base_mining_rate;
  referral_bonus := (l1_count * settings.referral_level1_rate) + (l2_count * settings.referral_level2_rate);
  final_rate := LEAST(base_rate + referral_bonus, settings.mining_cap);

  RETURN final_rate;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Calculate mining rewards for a time period
CREATE OR REPLACE FUNCTION calculate_mining_reward(
  p_rate DECIMAL,
  p_hours DECIMAL,
  p_halving_mult DECIMAL DEFAULT 1.0,
  p_event_mult DECIMAL DEFAULT 1.0
)
RETURNS DECIMAL AS $$
BEGIN
  RETURN p_rate * p_hours * p_halving_mult * p_event_mult;
END;
$$ LANGUAGE plpgsql;

-- Process mining for a user (called on login and periodically)
CREATE OR REPLACE FUNCTION process_user_mining(p_user_id UUID)
RETURNS JSONB AS $$
DECLARE
  profile RECORD;
  settings RECORD;
  hours_elapsed DECIMAL;
  halving_mult DECIMAL;
  event_mult DECIMAL;
  mined_amount DECIMAL;
  remaining_supply DECIMAL;
  new_balance DECIMAL;
BEGIN
  SELECT * INTO profile FROM profiles WHERE id = p_user_id FOR UPDATE;
  SELECT * INTO settings FROM system_settings LIMIT 1 FOR UPDATE;

  IF profile IS NULL THEN
    RETURN jsonb_build_object('error', 'User not found');
  END IF;

  IF profile.user_status != 'active' OR profile.mining_status != 'active' THEN
    RETURN jsonb_build_object('mined', 0, 'status', profile.mining_status);
  END IF;

  IF NOT settings.mining_enabled THEN
    RETURN jsonb_build_object('mined', 0, 'status', 'paused');
  END IF;

  remaining_supply := settings.total_supply - settings.total_mined;
  IF remaining_supply <= 0 THEN
    UPDATE profiles SET mining_status = 'stopped' WHERE id = p_user_id;
    RETURN jsonb_build_object('mined', 0, 'status', 'stopped');
  END IF;

  hours_elapsed := EXTRACT(EPOCH FROM (NOW() - COALESCE(profile.last_mining_calc, profile.created_at))) / 3600.0;
  IF hours_elapsed <= 0 THEN
    RETURN jsonb_build_object('mined', 0, 'status', 'active');
  END IF;

  halving_mult := get_halving_multiplier(settings.total_mined);
  event_mult := get_event_multiplier();

  IF halving_mult <= 0 THEN
    UPDATE profiles SET mining_status = 'stopped', last_mining_calc = NOW() WHERE id = p_user_id;
    RETURN jsonb_build_object('mined', 0, 'status', 'stopped');
  END IF;

  mined_amount := calculate_mining_reward(profile.mining_rate, hours_elapsed, halving_mult, event_mult);
  mined_amount := LEAST(mined_amount, remaining_supply);

  IF mined_amount > 0 THEN
    new_balance := profile.balance + mined_amount;

    UPDATE profiles SET
      balance = new_balance,
      total_mined = total_mined + mined_amount,
      lifetime_earnings = lifetime_earnings + mined_amount,
      last_mining_calc = NOW(),
      updated_at = NOW()
    WHERE id = p_user_id;

    UPDATE system_settings SET
      total_mined = total_mined + mined_amount,
      current_halving_stage = get_halving_stage(total_mined + mined_amount),
      halving_multiplier = get_halving_multiplier(total_mined + mined_amount),
      updated_at = NOW();

    INSERT INTO mining_records (user_id, amount, rate, period_start, period_end, halving_multiplier, event_multiplier)
    VALUES (p_user_id, mined_amount, profile.mining_rate, profile.last_mining_calc, NOW(), halving_mult, event_mult);

    INSERT INTO mining_transactions (user_id, amount, type, description, balance_after)
    VALUES (p_user_id, mined_amount, 'mine', 'Mining reward', new_balance);
  ELSE
    UPDATE profiles SET last_mining_calc = NOW() WHERE id = p_user_id;
  END IF;

  RETURN jsonb_build_object(
    'mined', mined_amount,
    'balance', COALESCE(new_balance, profile.balance),
    'status', 'active',
    'hours', hours_elapsed
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Check and update referral qualifications
CREATE OR REPLACE FUNCTION check_referral_qualifications()
RETURNS void AS $$
DECLARE
  ref RECORD;
  settings RECORD;
BEGIN
  SELECT * INTO settings FROM system_settings LIMIT 1;

  FOR ref IN
    SELECT r.*, p.total_mined, p.email_verified, p.user_status
    FROM referrals r
    JOIN profiles p ON p.id = r.referred_id
    WHERE r.is_qualified = false
  LOOP
    IF ref.email_verified AND ref.user_status = 'active' AND ref.total_mined >= settings.referral_qualification_min THEN
      UPDATE referrals SET is_qualified = true, qualified_at = NOW() WHERE id = ref.id;

      INSERT INTO notifications (user_id, type, title, message)
      VALUES (ref.referrer_id, 'referral_qualified', 'Referral Qualified!',
        'Your referral has qualified and is now boosting your mining rate.');

      PERFORM calculate_mining_rate(ref.referrer_id);
      UPDATE profiles SET mining_rate = calculate_mining_rate(id), updated_at = NOW()
      WHERE id = ref.referrer_id;
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Handle new user registration
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
DECLARE
  ref_code TEXT;
  referrer_profile RECORD;
  settings RECORD;
  bonus DECIMAL;
BEGIN
  -- Generate unique referral code
  LOOP
    ref_code := generate_referral_code();
    EXIT WHEN NOT EXISTS (SELECT 1 FROM profiles WHERE referral_code = ref_code);
  END LOOP;

  SELECT * INTO settings FROM system_settings LIMIT 1;
  bonus := settings.new_user_bonus;

  INSERT INTO profiles (id, full_name, username, email, referral_code, balance, mining_status)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', 'User'),
    COALESCE(NEW.raw_user_meta_data->>'username', 'user_' || substr(NEW.id::text, 1, 8)),
    NEW.email,
    ref_code,
    0,
    'paused'
  );

  -- Handle referral if provided
  IF NEW.raw_user_meta_data->>'referral_code' IS NOT NULL THEN
    SELECT * INTO referrer_profile
    FROM profiles
    WHERE referral_code = UPPER(NEW.raw_user_meta_data->>'referral_code');

    IF referrer_profile IS NOT NULL THEN
      UPDATE profiles SET referred_by = referrer_profile.id WHERE id = NEW.id;

      INSERT INTO referrals (referrer_id, referred_id, level) VALUES (referrer_profile.id, NEW.id, 1);

      INSERT INTO notifications (user_id, type, title, message)
      VALUES (referrer_profile.id, 'referral_registered', 'New Referral!',
        'Someone registered using your referral code.');

      -- Level 2 referral
      IF referrer_profile.referred_by IS NOT NULL THEN
        INSERT INTO referrals (referrer_id, referred_id, level)
        VALUES (referrer_profile.referred_by, NEW.id, 2)
        ON CONFLICT DO NOTHING;
      END IF;
    END IF;
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- Grant email verification bonus
CREATE OR REPLACE FUNCTION grant_verification_bonus(p_user_id UUID)
RETURNS void AS $$
DECLARE
  settings RECORD;
  profile RECORD;
BEGIN
  SELECT * INTO profile FROM profiles WHERE id = p_user_id;
  SELECT * INTO settings FROM system_settings LIMIT 1;

  IF profile.email_verified THEN RETURN; END IF;

  UPDATE profiles SET
    email_verified = true,
    balance = balance + settings.new_user_bonus,
    lifetime_earnings = lifetime_earnings + settings.new_user_bonus,
    mining_status = 'active',
    last_login = NOW(),
    last_mining_calc = NOW(),
    updated_at = NOW()
  WHERE id = p_user_id;

  INSERT INTO mining_transactions (user_id, amount, type, description, balance_after)
  VALUES (p_user_id, settings.new_user_bonus, 'bonus', 'Email verification bonus',
    (SELECT balance FROM profiles WHERE id = p_user_id));

  INSERT INTO notifications (user_id, type, title, message)
  VALUES (p_user_id, 'reward_claimed', 'Welcome Bonus!',
    'You received ' || settings.new_user_bonus || ' RCoins for verifying your email.');
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Update mining rate on profile changes
CREATE OR REPLACE FUNCTION update_user_mining_rate()
RETURNS TRIGGER AS $$
BEGIN
  NEW.mining_rate := calculate_mining_rate(NEW.id);
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Check daily login requirement
CREATE OR REPLACE FUNCTION check_daily_login(p_user_id UUID)
RETURNS JSONB AS $$
DECLARE
  profile RECORD;
  settings RECORD;
  hours_since_login DECIMAL;
BEGIN
  SELECT * INTO profile FROM profiles WHERE id = p_user_id;
  SELECT * INTO settings FROM system_settings LIMIT 1;

  IF profile.last_login IS NULL THEN
    RETURN jsonb_build_object('status', 'active', 'needs_login', false);
  END IF;

  hours_since_login := EXTRACT(EPOCH FROM (NOW() - profile.last_login)) / 3600.0;

  IF hours_since_login > settings.daily_login_hours THEN
    IF profile.mining_status = 'active' THEN
      UPDATE profiles SET mining_status = 'paused' WHERE id = p_user_id;
      INSERT INTO notifications (user_id, type, title, message)
      VALUES (p_user_id, 'mining_paused', 'Mining Paused',
        'Your mining has been paused. Log in to resume.');
    END IF;
    RETURN jsonb_build_object('status', 'paused', 'needs_login', true, 'hours_overdue', hours_since_login - settings.daily_login_hours);
  END IF;

  IF profile.mining_status = 'paused' AND profile.email_verified THEN
    UPDATE profiles SET mining_status = 'active', last_login = NOW(), last_mining_calc = NOW() WHERE id = p_user_id;
    INSERT INTO notifications (user_id, type, title, message)
    VALUES (p_user_id, 'mining_resumed', 'Mining Resumed', 'Welcome back! Your mining is now active.');
    RETURN jsonb_build_object('status', 'active', 'needs_login', false, 'resumed', true);
  END IF;

  UPDATE profiles SET last_login = NOW() WHERE id = p_user_id;
  RETURN jsonb_build_object('status', profile.mining_status, 'needs_login', false);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Claim daily reward
CREATE OR REPLACE FUNCTION claim_daily_reward(p_user_id UUID)
RETURNS JSONB AS $$
DECLARE
  profile RECORD;
  config RECORD;
  streak INTEGER;
  last_claim_date DATE;
  today DATE := CURRENT_DATE;
BEGIN
  SELECT * INTO profile FROM profiles WHERE id = p_user_id;

  IF profile.last_daily_reward IS NOT NULL THEN
    last_claim_date := profile.last_daily_reward::DATE;
    IF last_claim_date = today THEN
      RETURN jsonb_build_object('error', 'Already claimed today');
    END IF;
    IF last_claim_date = today - 1 THEN
      streak := profile.daily_streak + 1;
    ELSE
      streak := 1;
    END IF;
  ELSE
    streak := 1;
  END IF;

  SELECT * INTO config FROM daily_reward_config
  WHERE day_number = LEAST(streak, 7) AND enabled = true
  ORDER BY day_number DESC LIMIT 1;

  IF config IS NULL THEN
    SELECT * INTO config FROM daily_reward_config WHERE day_number = 1;
  END IF;

  UPDATE profiles SET
    balance = balance + config.reward_amount,
    lifetime_earnings = lifetime_earnings + config.reward_amount,
    daily_streak = streak,
    last_daily_reward = NOW(),
    updated_at = NOW()
  WHERE id = p_user_id;

  INSERT INTO daily_rewards (user_id, day_number, amount, streak)
  VALUES (p_user_id, streak, config.reward_amount, streak);

  INSERT INTO mining_transactions (user_id, amount, type, description, balance_after)
  VALUES (p_user_id, config.reward_amount, 'daily', 'Day ' || streak || ' daily reward',
    (SELECT balance FROM profiles WHERE id = p_user_id));

  INSERT INTO notifications (user_id, type, title, message)
  VALUES (p_user_id, 'daily_reward', 'Daily Reward!',
    'You earned ' || config.reward_amount || ' RCoins! Streak: ' || streak || ' days');

  RETURN jsonb_build_object('amount', config.reward_amount, 'streak', streak);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Create notification helper
CREATE OR REPLACE FUNCTION create_notification(
  p_user_id UUID,
  p_type notification_type,
  p_title TEXT,
  p_message TEXT,
  p_metadata JSONB DEFAULT '{}'
)
RETURNS UUID AS $$
DECLARE
  notif_id UUID;
BEGIN
  INSERT INTO notifications (user_id, type, title, message, metadata)
  VALUES (p_user_id, p_type, p_title, p_message, p_metadata)
  RETURNING id INTO notif_id;
  RETURN notif_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
