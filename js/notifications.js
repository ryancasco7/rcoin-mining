/**
 * RCoin Mining - Notifications System
 */

const Notifications = {
  unreadCount: 0,

  async getAll(limit = 50) {
    const user = await Auth.getCurrentUser();
    if (!user) return [];

    const { data } = await getSupabase()
      .from('notifications')
      .select('*')
      .eq('user_id', user.id)
      .order('created_at', { ascending: false })
      .limit(limit);

    return data || [];
  },

  async getUnreadCount() {
    const user = await Auth.getCurrentUser();
    if (!user) return 0;

    const { count } = await getSupabase()
      .from('notifications')
      .select('*', { count: 'exact', head: true })
      .eq('user_id', user.id)
      .eq('is_read', false);

    this.unreadCount = count || 0;
    return this.unreadCount;
  },

  async markRead(id) {
    await getSupabase()
      .from('notifications')
      .update({ is_read: true })
      .eq('id', id);
    await this.updateBadge();
  },

  async markAllRead() {
    const user = await Auth.getCurrentUser();
    if (!user) return;

    await getSupabase()
      .from('notifications')
      .update({ is_read: true })
      .eq('user_id', user.id)
      .eq('is_read', false);

    await this.updateBadge();
    Toast.show('All notifications marked as read', 'success');
  },

  async deleteNotification(id) {
    await getSupabase()
      .from('notifications')
      .delete()
      .eq('id', id);
  },

  async updateBadge() {
    const count = await this.getUnreadCount();
    document.querySelectorAll('.notification-badge').forEach(el => {
      el.textContent = count > 0 ? count : '';
      el.style.display = count > 0 ? 'flex' : 'none';
    });
  },

  subscribeRealtime() {
    Auth.getCurrentUser().then(user => {
      if (!user) return;
      getSupabase()
        .channel('notifications')
        .on('postgres_changes', {
          event: 'INSERT',
          schema: 'public',
          table: 'notifications',
          filter: `user_id=eq.${user.id}`
        }, (payload) => {
          this.onNewNotification?.(payload.new);
          this.updateBadge();
        })
        .subscribe();
    });
  },

  getIcon(type) {
    const icons = {
      referral_registered: '👥',
      referral_qualified: '✅',
      mining_paused: '⏸️',
      mining_resumed: '▶️',
      daily_reward: '🎁',
      announcement: '📢',
      reward_claimed: '💰',
      achievement: '🏆',
      withdrawal: '💸',
      system: '⚙️'
    };
    return icons[type] || '🔔';
  },

  renderList(container, notifications) {
    if (!container) return;
    if (!notifications?.length) {
      container.innerHTML = '<p class="empty-state">No notifications yet</p>';
      return;
    }

    container.innerHTML = notifications.map(n => `
      <div class="notification-item glass-card ${n.is_read ? '' : 'unread'}" data-id="${n.id}">
        <div class="notification-icon">${this.getIcon(n.type)}</div>
        <div class="notification-content">
          <strong>${Utils.escapeHtml(n.title)}</strong>
          <p>${Utils.escapeHtml(n.message)}</p>
          <span class="notification-time">${Utils.timeAgo(n.created_at)}</span>
        </div>
        <div class="notification-actions">
          ${!n.is_read ? `<button class="btn-icon" onclick="Notifications.markRead('${n.id}')" title="Mark read">✓</button>` : ''}
          <button class="btn-icon" onclick="Notifications.deleteNotification('${n.id}')" title="Delete">×</button>
        </div>
      </div>
    `).join('');
  }
};
