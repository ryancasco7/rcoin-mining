/**
 * RCoin Mining - Configuration
 * Replace with your Supabase project credentials
 */
const RCOIN_CONFIG = {
  supabase: {
    url: 'https://iwmrxfmwkebobstuyfzr.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Iml3bXJ4Zm13a2Vib2JzdHV5ZnpyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODEwMzM1NTgsImV4cCI6MjA5NjYwOTU1OH0.q587VpFBQNxh7vTvECuZ3BuvQfaNUET-cpxFQycCrcw'
  },
  app: {
    name: 'RCoin Mining',
    url: 'https://rcoin.app',
    version: '1.0.0'
  },
  captcha: {
    siteKey: 'YOUR_TURNSTILE_OR_RECAPTCHA_SITE_KEY',
    enabled: true
  },
  mining: {
    refreshInterval: 30000,
    displayDecimals: 4
  },
  storage: {
    avatarBucket: 'avatars',
    maxAvatarSize: 2 * 1024 * 1024
  }
};

if (typeof module !== 'undefined') module.exports = RCOIN_CONFIG;
