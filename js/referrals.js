/**
 * RCoin Mining - Referral System
 */

const Referrals = {
  async getStats() {
    const user = await Auth.getCurrentUser();
    if (!user) return null;

    const sb = getSupabase();
    const profile = await Auth.getProfile();

    const { data: allReferrals } = await sb
      .from('referrals')
      .select('*, referred:referred_id(id, username, avatar_url, email_verified, total_mined, created_at)')
      .eq('referrer_id', user.id);

    const level1 = allReferrals?.filter(r => r.level === 1) || [];
    const level2 = allReferrals?.filter(r => r.level === 2) || [];
    const qualified = allReferrals?.filter(r => r.is_qualified) || [];
    const pending = allReferrals?.filter(r => !r.is_qualified) || [];

    const settings = await sb.from('system_settings').select('*').limit(1).single();
    const s = settings.data;

    const l1Bonus = level1.filter(r => r.is_qualified).length * (s?.referral_level1_rate || 0.1);
    const l2Bonus = level2.filter(r => r.is_qualified).length * (s?.referral_level2_rate || 0.05);

    return {
      referralCode: profile.referral_code,
      referralLink: `${RCOIN_CONFIG.app.url}/register.html?ref=${profile.referral_code}`,
      level1: level1.length,
      level2: level2.length,
      qualified: qualified.length,
      pending: pending.length,
      totalBonus: l1Bonus + l2Bonus,
      level1List: level1,
      level2List: level2,
      l1Bonus,
      l2Bonus
    };
  },

  async getRecentActivity(limit = 10) {
    const user = await Auth.getCurrentUser();
    if (!user) return [];

    const { data } = await getSupabase()
      .from('referrals')
      .select('*, referred:referred_id(username, avatar_url)')
      .eq('referrer_id', user.id)
      .order('created_at', { ascending: false })
      .limit(limit);

    return data || [];
  },

  renderDashboard(container) {
    this.getStats().then(stats => {
      if (!stats || !container) return;

      container.innerHTML = `
        <div class="referral-link-box glass-card">
          <label>Your Referral Link</label>
          <div class="copy-field">
            <input type="text" readonly value="${Utils.escapeHtml(stats.referralLink)}" id="referral-link-input">
            <button class="btn btn-primary btn-sm" onclick="Referrals.copyLink()">Copy</button>
          </div>
          <div class="referral-code">Code: <strong>${stats.referralCode}</strong></div>
        </div>
        <div class="stats-grid">
          <div class="stat-card glass-card">
            <span class="stat-value">${stats.level1}</span>
            <span class="stat-label">Direct Referrals</span>
          </div>
          <div class="stat-card glass-card">
            <span class="stat-value">${stats.level2}</span>
            <span class="stat-label">Level 2 Referrals</span>
          </div>
          <div class="stat-card glass-card">
            <span class="stat-value">${stats.qualified}</span>
            <span class="stat-label">Qualified</span>
          </div>
          <div class="stat-card glass-card">
            <span class="stat-value">${stats.pending}</span>
            <span class="stat-label">Pending</span>
          </div>
          <div class="stat-card glass-card highlight">
            <span class="stat-value">+${Utils.formatNumber(stats.totalBonus, 2)}</span>
            <span class="stat-label">RC/hour Bonus</span>
          </div>
        </div>
      `;
    });
  },

  async copyLink() {
    const input = document.getElementById('referral-link-input');
    if (input) {
      await Utils.copyToClipboard(input.value);
      Toast.show('Referral link copied!', 'success');
    }
  },

  renderReferralList(container, referrals) {
    if (!container) return;
    if (!referrals?.length) {
      container.innerHTML = '<p class="empty-state">No referrals yet. Share your link to get started!</p>';
      return;
    }

    container.innerHTML = referrals.map(r => `
      <div class="referral-item glass-card">
        <div class="referral-avatar">${Utils.getInitials(r.referred?.username)}</div>
        <div class="referral-info">
          <strong>${Utils.escapeHtml(r.referred?.username || 'Unknown')}</strong>
          <span>Level ${r.level} · ${Utils.timeAgo(r.created_at)}</span>
        </div>
        <span class="badge ${r.is_qualified ? 'badge-success' : 'badge-warning'}">
          ${r.is_qualified ? 'Qualified' : 'Pending'}
        </span>
      </div>
    `).join('');
  }
};
