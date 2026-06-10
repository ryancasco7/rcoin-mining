-- RCoin Mining - Seed Data & Admin Setup
-- After creating your first user via registration, run:
-- UPDATE profiles SET is_admin = true WHERE email = 'your-admin@email.com';

-- Create storage bucket for avatars (run in Supabase Dashboard > Storage)
-- Bucket name: avatars
-- Public: true
-- Allowed MIME types: image/jpeg, image/png, image/webp, image/gif
-- Max file size: 2MB

-- Enable Realtime for key tables (Supabase Dashboard > Database > Replication)
-- Enable replication for: profiles, notifications, system_settings, announcements
