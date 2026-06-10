/**
 * RCoin Mining - Achievement System
 */

const Achievements = {
  async getAll() {
    const { data } = await getSupabase()
      .from('achievements')
      .select('*')
      .eq('enabled', true);

    return data || [];
  },

  async getUserAchievements() {
    const user = await Auth.getCurrentUser();
    if (!user) return [];

    const { data } = await getSupabase()
      .from('user_achievements')
      .select('*, achievement:achievement_id(*)')
      .eq('user_id', user.id);

    return data || [];
  },

  async checkAndUnlock() {
    const user = await Auth.getCurrentUser();
    if (!user) return;

    const [achievements, userAchievements, profile, referrals] = await Promise.all([
      this.getAll(),
      this.getUserAchievements(),
      Auth.getProfile(),
      getSupabase().from('referrals').select('id').eq('referrer_id', user.id).eq('level', 1)
    ]);

    const unlocked = new Set(userAchievements.map(ua => ua.achievement_id));
    const sb = getSupabase();

    for (const ach of achievements) {
      if (unlocked.has(ach.id)) continue;

      let earned = false;
      switch (ach.requirement_type) {
        case 'total_mined':
          earned = Number(profile.total_mined) >= ach.requirement_value;
          break;
        case 'referrals':
          earned = (referrals.data?.length || 0) >= ach.requirement_value;
          break;
        case 'streak':
          earned = profile.daily_streak >= ach.requirement_value;
          break;
        case 'mining_rate':
          earned = Number(profile.mining_rate) >= ach.requirement_value;
          break;
      }

      if (earned) {
        await sb.from('user_achievements').insert({
          user_id: user.id,
          achievement_id: ach.id
        });

        if (ach.bonus_amount > 0) {
          const newBalance = Number(profile.balance) + Number(ach.bonus_amount);
          await sb.from('profiles').update({
            balance: newBalance,
            lifetime_earnings: Number(profile.lifetime_earnings) + Number(ach.bonus_amount)
          }).eq('id', user.id);

          await sb.from('mining_transactions').insert({
            user_id: user.id,
            amount: ach.bonus_amount,
            type: 'achievement',
            description: `Achievement: ${ach.name}`,
            balance_after: newBalance
          });
        }

        await sb.from('notifications').insert({
          user_id: user.id,
          type: 'achievement',
          title: 'Achievement Unlocked!',
          message: `${ach.icon} ${ach.name} - ${ach.description}`
        });
      }
    }
  },

  renderBadges(container) {
    Promise.all([this.getAll(), this.getUserAchievements()]).then(([all, userAch]) => {
      if (!container) return;
      const unlocked = new Set(userAch.map(ua => ua.achievement_id));

      container.innerHTML = all.map(ach => `
        <div class="achievement-badge ${unlocked.has(ach.id) ? 'unlocked' : 'locked'}" title="${Utils.escapeHtml(ach.description)}">
          <span class="ach-icon">${ach.icon}</span>
          <span class="ach-name">${Utils.escapeHtml(ach.name)}</span>
          ${unlocked.has(ach.id) ? '<span class="ach-check">✓</span>' : ''}
        </div>
      `).join('');
    });
  }
};
