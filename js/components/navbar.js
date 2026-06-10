/**
 * RCoin Mining - Navigation Components
 */

const Navbar = {
  render(container, profile) {
    if (!container) return;

    container.innerHTML = `
      <nav class="sidebar">
        <div class="sidebar-header">
          <a href="/dashboard.html" class="logo">
            <span class="logo-icon">◆</span>
            <span class="logo-text">RCoin</span>
          </a>
        </div>
        <ul class="nav-links">
          <li><a href="/dashboard.html" class="nav-link" data-page="dashboard"><span class="nav-icon">📊</span> Dashboard</a></li>
          <li><a href="/referrals.html" class="nav-link" data-page="referrals"><span class="nav-icon">👥</span> Referrals</a></li>
          <li><a href="/leaderboard.html" class="nav-link" data-page="leaderboard"><span class="nav-icon">🏆</span> Leaderboard</a></li>
          <li><a href="/rewards.html" class="nav-link" data-page="rewards"><span class="nav-icon">🎁</span> Rewards</a></li>
          <li><a href="/notifications.html" class="nav-link" data-page="notifications">
            <span class="nav-icon">🔔</span> Notifications
            <span class="notification-badge"></span>
          </a></li>
          <li><a href="/profile.html" class="nav-link" data-page="profile"><span class="nav-icon">👤</span> Profile</a></li>
          ${profile?.is_admin ? '<li><a href="/admin/index.html" class="nav-link admin-link"><span class="nav-icon">⚙️</span> Admin</a></li>' : ''}
        </ul>
        <div class="sidebar-footer">
          <div class="user-mini">
            <div class="user-avatar">${profile?.avatar_url
              ? `<img src="${profile.avatar_url}" alt="">`
              : Utils.getInitials(profile?.username)}</div>
            <div class="user-info">
              <strong>${Utils.escapeHtml(profile?.username || '')}</strong>
              <span>${Utils.formatRCoin(profile?.balance || 0)}</span>
            </div>
          </div>
          <button class="btn btn-ghost btn-sm" onclick="Auth.logout()">Logout</button>
        </div>
      </nav>
    `;

    const currentPage = window.location.pathname.split('/').pop().replace('.html', '');
    container.querySelectorAll('.nav-link').forEach(link => {
      if (link.dataset.page === currentPage) link.classList.add('active');
    });

    Notifications.updateBadge();
  }
};
