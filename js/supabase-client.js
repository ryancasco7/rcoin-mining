/**
 * RCoin Mining - Supabase Client Initialization
 */
let supabaseClient = null;

function initSupabase() {
  if (supabaseClient) return supabaseClient;
  if (typeof supabase === 'undefined') {
    console.error('Supabase SDK not loaded');
    return null;
  }
  supabaseClient = supabase.createClient(
    RCOIN_CONFIG.supabase.url,
    RCOIN_CONFIG.supabase.anonKey,
    {
      auth: {
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: true
      }
    }
  );
  return supabaseClient;
}

function getSupabase() {
  return supabaseClient || initSupabase();
}
