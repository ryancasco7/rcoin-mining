/**
 * RCoin Mining - Mining Engine
 */

const Mining = {
  intervalId: null,
  currentProfile: null,
  systemSettings: null,

  async init() {
    await this.loadSettings();
    this.currentProfile = await Auth.getProfile();
    await this.processMining();
    this.startAutoRefresh();
    this.subscribeRealtime();
  },

  async loadSettings() {
    const sb = getSupabase();
    const { data } = await sb.from('system_settings').select('*').limit(1).single();
    this.systemSettings = data;
    return data;
  },

  async processMining() {
    const user = await Auth.getCurrentUser();
    if (!user) return null;

    const sb = getSupabase();
    const { data, error } = await sb.rpc('process_user_mining', { p_user_id: user.id });
    if (error) console.error('Mining error:', error);

    this.currentProfile = await Auth.getProfile();
    return data;
  },

  startAutoRefresh() {
    if (this.intervalId) clearInterval(this.intervalId);
    this.intervalId = setInterval(() => this.processMining(), RCOIN_CONFIG.mining.refreshInterval);
  },

  stopAutoRefresh() {
    if (this.intervalId) {
      clearInterval(this.intervalId);
      this.intervalId = null;
    }
  },

  subscribeRealtime() {
    const user = getSupabase().auth.getUser();
    user.then(({ data: { user: u } }) => {
      if (!u) return;
      getSupabase()
        .channel('mining-updates')
        .on('postgres_changes', {
          event: 'UPDATE',
          schema: 'public',
          table: 'profiles',
          filter: `id=eq.${u.id}`
        }, (payload) => {
          this.currentProfile = payload.new;
          this.onProfileUpdate?.(payload.new);
        })
        .subscribe();
    });
  },

  getMiningStatus() {
    if (!this.currentProfile) return { status: 'unknown', label: 'Unknown', class: 'status-unknown' };
    const map = {
      active: { label: 'Active', class: 'status-active' },
      paused: { label: 'Paused', class: 'status-paused' },
      stopped: { label: 'Stopped', class: 'status-stopped' }
    };
    return { status: this.currentProfile.mining_status, ...map[this.currentProfile.mining_status] };
  },

  getNextRequiredLogin() {
    if (!this.currentProfile?.last_login || !this.systemSettings) return null;
    const lastLogin = new Date(this.currentProfile.last_login);
    const deadline = new Date(lastLogin.getTime() + this.systemSettings.daily_login_hours * 3600000);
    return deadline;
  },

  getSupplyInfo() {
    if (!this.systemSettings) return null;
    const total = Number(this.systemSettings.total_supply);
    const mined = Number(this.systemSettings.total_mined);
    return {
      total,
      mined,
      remaining: total - mined,
      progress: Utils.calculateProgress(mined, total),
      halvingStage: this.systemSettings.current_halving_stage,
      halvingName: Utils.getHalvingStageName(this.systemSettings.current_halving_stage),
      multiplier: this.systemSettings.halving_multiplier
    };
  },

  async getRecentHistory(limit = 10) {
    const user = await Auth.getCurrentUser();
    if (!user) return [];

    const { data } = await getSupabase()
      .from('mining_transactions')
      .select('*')
      .eq('user_id', user.id)
      .order('created_at', { ascending: false })
      .limit(limit);

    return data || [];
  },

  renderSupplyBar(container) {
    const supply = this.getSupplyInfo();
    if (!supply || !container) return;

    container.innerHTML = `
      <div class="supply-progress">
        <div class="supply-progress-bar" style="width: ${supply.progress}%"></div>
      </div>
      <div class="supply-stats">
        <span>${Utils.formatNumber(supply.mined, 0)} mined</span>
        <span>${Utils.formatNumber(supply.remaining, 0)} remaining</span>
      </div>
    `;
  },

  renderMiningCard(container) {
    if (!this.currentProfile || !container) return;
    const status = this.getMiningStatus();
    const nextLogin = this.getNextRequiredLogin();

    container.innerHTML = `
      <div class="mining-status ${status.class}">
        <span class="status-dot"></span>
        ${status.label}
      </div>
      <div class="mining-rate">
        <span class="rate-value">${Utils.formatRCoin(this.currentProfile.mining_rate)}</span>
        <span class="rate-label">/ hour</span>
      </div>
      <div class="mining-balance">
        <span class="balance-value">${Utils.formatRCoin(this.currentProfile.balance)}</span>
        <span class="balance-label">Current Balance</span>
      </div>
      <div class="mining-meta">
        <div><span>Last Login</span><strong>${Utils.formatDateTime(this.currentProfile.last_login)}</strong></div>
        <div><span>Next Required</span><strong>${nextLogin ? Utils.formatDateTime(nextLogin) : '—'}</strong></div>
        <div><span>Total Mined</span><strong>${Utils.formatRCoin(this.currentProfile.total_mined)}</strong></div>
      </div>
    `;
  }
};
