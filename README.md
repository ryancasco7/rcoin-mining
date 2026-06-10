# RCoin Mining Platform

A production-ready virtual mining and rewards web application built with HTML5, CSS3, Vanilla JavaScript, and Supabase.

> **RCoin is NOT a cryptocurrency.** RCoin is a centralized digital rewards ecosystem powered by Supabase.

## Features

- **Continuous Mining** — Server-side timestamp-based mining that runs offline
- **Referral System** — Two-level referral boosts with qualification rules
- **Supply Management** — 100B total supply with halving milestones
- **Daily Rewards** — Streak-based daily check-in bonuses
- **Tasks & Missions** — Configurable user tasks with rewards
- **Achievements** — Badge system with bonus RCoins
- **Leaderboards** — Global rankings across multiple categories
- **Notifications** — Real-time notification center
- **Anti-Cheat** — Device fingerprinting, duplicate detection, activity logging
- **Admin Dashboard** — Full platform management panel
- **Events** — Mining boost and promotional events
- **Withdrawals** — Prepared withdrawal module (disabled by default)

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Frontend | HTML5, CSS3, Vanilla JavaScript (ES6+) |
| Backend | Supabase (Auth, Database, Storage, Realtime) |
| Scheduled Jobs | Python 3 (optional) |
| Deployment | GitHub Pages, Netlify, Vercel |

## Project Structure

```
├── index.html              # Landing page
├── login.html              # Authentication
├── register.html           # Registration with CAPTCHA
├── dashboard.html          # Main user dashboard
├── referrals.html          # Referral management
├── leaderboard.html        # Global rankings
├── rewards.html            # Rewards center (coming soon)
├── profile.html            # User profile & settings
├── notifications.html      # Notification center
├── admin/                  # Admin dashboard pages
├── css/                    # Stylesheets (dark glassmorphism theme)
├── js/                     # JavaScript modules
│   ├── config.js           # App configuration
│   ├── auth.js             # Authentication
│   ├── mining.js           # Mining engine
│   ├── referrals.js        # Referral system
│   ├── notifications.js    # Notifications
│   ├── daily-rewards.js    # Daily check-in
│   ├── tasks.js            # Tasks & missions
│   ├── achievements.js     # Achievement system
│   ├── leaderboard.js      # Leaderboards
│   ├── fingerprint.js      # Device fingerprinting
│   ├── security.js         # Security utilities
│   ├── admin.js            # Admin functions
│   └── components/         # UI components
├── supabase/               # Database schema & functions
│   ├── schema.sql          # Tables, indexes, enums
│   ├── functions.sql       # Database functions & triggers
│   ├── rls.sql             # Row Level Security policies
│   └── seed.sql            # Seed data & setup notes
└── python/                 # Scheduled background jobs
    └── scheduled_jobs.py
```

## Setup Guide

### 1. Create Supabase Project

1. Go to [supabase.com](https://supabase.com) and create a new project
2. Note your **Project URL** and **anon key** from Settings > API

### 2. Run Database Migrations

In the Supabase SQL Editor, run these files in order:

1. `supabase/schema.sql` — Creates all tables
2. `supabase/functions.sql` — Creates functions and triggers
3. `supabase/rls.sql` — Enables Row Level Security

### 3. Configure Storage

1. Go to Storage in Supabase Dashboard
2. Create a bucket named `avatars` (public, 2MB max)
3. Set allowed MIME types: `image/jpeg`, `image/png`, `image/webp`, `image/gif`

### 4. Enable Realtime

In Database > Replication, enable realtime for:
- `profiles`
- `notifications`
- `system_settings`
- `announcements`

### 5. Configure Authentication

In Authentication > Settings:
- Enable email confirmations
- Set Site URL to your deployment URL
- Add redirect URLs for login/register pages

### 6. Configure the App

Edit `js/config.js`:

```javascript
const RCOIN_CONFIG = {
  supabase: {
    url: 'https://your-project.supabase.co',
    anonKey: 'your-anon-key'
  },
  captcha: {
    siteKey: 'your-turnstile-site-key',
    enabled: true
  }
};
```

Also update the Turnstile site key in `register.html`.

### 7. Create Admin User

1. Register a user through the app
2. Verify their email
3. Run in SQL Editor:

```sql
UPDATE profiles SET is_admin = true WHERE email = 'admin@example.com';
```

### 8. Deploy

**GitHub Pages:**
```bash
git init && git add . && git commit -m "Initial commit"
git remote add origin https://github.com/youruser/rcoin-mining.git
git push -u origin main
# Enable GitHub Pages from repo Settings > Pages
```

**Netlify:** Connect repo or drag-and-drop the folder. `netlify.toml` is included.

**Vercel:** `vercel.json` is included. Run `vercel` in the project root.

### 9. Scheduled Jobs (Optional)

```bash
cd python
pip install -r requirements.txt
cp ../.env.example .env  # Add your service role key
python scheduled_jobs.py --job all
```

Set up a cron job or GitHub Action to run every 15-30 minutes:

```yaml
# .github/workflows/scheduled-jobs.yml
on:
  schedule:
    - cron: '*/15 * * * *'
jobs:
  mining:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with:
          python-version: '3.11'
      - run: pip install -r python/requirements.txt
      - run: python python/scheduled_jobs.py --job all
        env:
          SUPABASE_URL: ${{ secrets.SUPABASE_URL }}
          SUPABASE_SERVICE_ROLE_KEY: ${{ secrets.SUPABASE_SERVICE_ROLE_KEY }}
```

## Mining Engine

Mining is calculated server-side using PostgreSQL functions:

- **Base Rate:** 1 RC/hour (admin configurable)
- **Referral Boost:** +0.1 RC/hr (L1), +0.05 RC/hr (L2)
- **Mining Cap:** 100 RC/hr maximum
- **Daily Login:** Required every 24 hours or mining pauses
- **Halving:** Rewards reduce at 25B, 50B, 75B mined; stops at 100B

Mining rewards are processed on:
- User login
- Dashboard auto-refresh (30s interval)
- Python scheduled jobs (batch processing)

## Security

- Row Level Security on all tables
- Email verification required
- CAPTCHA on registration (Cloudflare Turnstile)
- Device fingerprinting and duplicate detection
- Client-side input sanitization (XSS prevention)
- Rate limiting on auth actions
- Activity and admin audit logging
- Security headers via Netlify/Vercel config

## License

MIT
