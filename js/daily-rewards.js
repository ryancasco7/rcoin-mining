/**
 * RCoin Mining - Daily Rewards & Streak System
 */

const DailyRewards = {
  async getConfig() {
    const { data } = await getSupabase()
      .from('daily_reward_config')
      .select('*')
      .eq('enabled', true)
      .order('day_number');

    return data || [];
  },

  async canClaim() {
    const profile = await Auth.getProfile();
    if (!profile) return false;

    if (!profile.last_daily_reward) return true;
    const lastClaim = new Date(profile.last_daily_reward).toDateString();
    const today = new Date().toDateString();
    return lastClaim !== today;
  },

  async claim() {
    const user = await Auth.getCurrentUser();
    if (!user) throw new Error('Not authenticated');

    const canClaim = await this.canClaim();
    if (!canClaim) throw new Error('Already claimed today');

    const { data, error } = await getSupabase().rpc('claim_daily_reward', {
      p_user_id: user.id
    });

    if (error) throw error;
    if (data?.error) throw new Error(data.error);
    return data;
  },

  async getHistory(limit = 30) {
    const user = await Auth.getCurrentUser();
    if (!user) return [];

    const { data } = await getSupabase()
      .from('daily_rewards')
      .select('*')
      .eq('user_id', user.id)
      .order('claimed_at', { ascending: false })
      .limit(limit);

    return data || [];
  },

  renderStreakCalendar(container) {
    Promise.all([this.getConfig(), Auth.getProfile(), this.canClaim()]).then(([config, profile, canClaim]) => {
      if (!container) return;
      const streak = profile?.daily_streak || 0;

      container.innerHTML = `
        <div class="streak-header">
          <span class="streak-count">🔥 ${streak} Day Streak</span>
          ${canClaim
            ? '<button class="btn btn-primary" id="claim-daily-btn">Claim Today\'s Reward</button>'
            : '<span class="claimed-badge">✓ Claimed Today</span>'}
        </div>
        <div class="streak-calendar">
          ${config.map(day => `
            <div class="streak-day ${streak >= day.day_number ? 'completed' : ''} ${day.is_bonus_day ? 'bonus' : ''}">
              <span class="day-num">Day ${day.day_number}</span>
              <span class="day-reward">${day.reward_amount} RC</span>
              ${day.is_bonus_day ? '<span class="bonus-tag">BONUS</span>' : ''}
            </div>
          `).join('')}
        </div>
      `;

      const btn = document.getElementById('claim-daily-btn');
      if (btn) {
        btn.addEventListener('click', async () => {
          try {
            Utils.showLoading(btn, true);
            const result = await this.claim();
            Toast.show(`Claimed ${result.amount} RCoins! Streak: ${result.streak} days`, 'success');
            this.renderStreakCalendar(container);
            Mining.processMining();
          } catch (err) {
            Toast.show(err.message, 'error');
          } finally {
            Utils.showLoading(btn, false);
          }
        });
      }
    });
  }
};
