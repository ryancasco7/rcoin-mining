/**
 * RCoin Mining - Leaderboards
 */

const Leaderboard = {
  async getRichest(limit = 50) {
    const { data } = await getSupabase()
      .from('leaderboard_richest')
      .select('*')
      .limit(limit);
    return data || [];
  },

  async getTopMiners(limit = 50) {
    const { data } = await getSupabase()
      .from('leaderboard_miners')
      .select('*')
      .limit(limit);
    return data || [];
  },

  async getReferralLeaders(limit = 50) {
    const { data } = await getSupabase()
      .from('leaderboard_referrals')
      .select('*')
      .limit(limit);
    return data || [];
  },

  async getMostActive(limit = 50) {
    const { data } = await getSupabase()
      .from('profiles')
      .select('id, username, avatar_url, total_mined, daily_streak, created_at')
      .eq('user_status', 'active')
      .eq('email_verified', true)
      .order('daily_streak', { ascending: false })
      .limit(limit);

    return (data || []).map((u, i) => ({ ...u, rank: i + 1 }));
  },

  getRankClass(rank) {
    if (rank === 1) return 'rank-gold';
    if (rank === 2) return 'rank-silver';
    if (rank === 3) return 'rank-bronze';
    return '';
  },

  renderTable(container, data, type) {
    if (!container) return;
    if (!data?.length) {
      container.innerHTML = '<p class="empty-state">No data available</p>';
      return;
    }

    const statKey = {
      richest: 'balance',
      miners: 'mining_rate',
      referrals: 'referral_count',
      active: 'daily_streak'
    }[type];

    const statLabel = {
      richest: 'Balance',
      miners: 'Rate/hr',
      referrals: 'Referrals',
      active: 'Streak'
    }[type];

    const formatStat = (item) => {
      const val = item[statKey];
      if (type === 'richest' || type === 'miners') return Utils.formatRCoin(val);
      return val;
    };

    container.innerHTML = `
      <table class="leaderboard-table">
        <thead>
          <tr><th>Rank</th><th>User</th><th>${statLabel}</th></tr>
        </thead>
        <tbody>
          ${data.map(item => `
            <tr class="${this.getRankClass(item.rank)}">
              <td class="rank-cell">#${item.rank}</td>
              <td class="user-cell">
                <div class="lb-avatar">${item.avatar_url
                  ? `<img src="${item.avatar_url}" alt="">`
                  : Utils.getInitials(item.username)}</div>
                <span>${Utils.escapeHtml(item.username)}</span>
              </td>
              <td class="stat-cell">${formatStat(item)}</td>
            </tr>
          `).join('')}
        </tbody>
      </table>
    `;
  }
};
