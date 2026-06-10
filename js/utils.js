/**
 * RCoin Mining - Utility Functions
 */

const Utils = {
  formatNumber(num, decimals = 2) {
    if (num === null || num === undefined) return '0';
    return Number(num).toLocaleString('en-US', {
      minimumFractionDigits: decimals,
      maximumFractionDigits: decimals
    });
  },

  formatRCoin(amount) {
    return this.formatNumber(amount, RCOIN_CONFIG.mining.displayDecimals) + ' RC';
  },

  formatDate(date) {
    if (!date) return '—';
    return new Date(date).toLocaleDateString('en-US', {
      year: 'numeric', month: 'short', day: 'numeric'
    });
  },

  formatDateTime(date) {
    if (!date) return '—';
    return new Date(date).toLocaleString('en-US', {
      year: 'numeric', month: 'short', day: 'numeric',
      hour: '2-digit', minute: '2-digit'
    });
  },

  timeAgo(date) {
    if (!date) return '—';
    const seconds = Math.floor((Date.now() - new Date(date)) / 1000);
    const intervals = [
      { label: 'year', seconds: 31536000 },
      { label: 'month', seconds: 2592000 },
      { label: 'day', seconds: 86400 },
      { label: 'hour', seconds: 3600 },
      { label: 'minute', seconds: 60 }
    ];
    for (const i of intervals) {
      const count = Math.floor(seconds / i.seconds);
      if (count >= 1) return `${count} ${i.label}${count > 1 ? 's' : ''} ago`;
    }
    return 'just now';
  },

  escapeHtml(str) {
    const div = document.createElement('div');
    div.textContent = str;
    return div.innerHTML;
  },

  sanitizeInput(str) {
    if (typeof str !== 'string') return '';
    return str.trim().replace(/[<>]/g, '');
  },

  validateEmail(email) {
    return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
  },

  validateUsername(username) {
    return /^[a-zA-Z0-9_]{3,20}$/.test(username);
  },

  validatePassword(password) {
    return password.length >= 8;
  },

  getQueryParam(name) {
    return new URLSearchParams(window.location.search).get(name);
  },

  debounce(fn, delay = 300) {
    let timer;
    return (...args) => {
      clearTimeout(timer);
      timer = setTimeout(() => fn(...args), delay);
    };
  },

  async copyToClipboard(text) {
    try {
      await navigator.clipboard.writeText(text);
      return true;
    } catch {
      const ta = document.createElement('textarea');
      ta.value = text;
      document.body.appendChild(ta);
      ta.select();
      document.execCommand('copy');
      document.body.removeChild(ta);
      return true;
    }
  },

  getInitials(name) {
    if (!name) return '?';
    return name.split(' ').map(n => n[0]).join('').toUpperCase().slice(0, 2);
  },

  calculateProgress(current, total) {
    if (!total) return 0;
    return Math.min((current / total) * 100, 100);
  },

  getHalvingStageName(stage) {
    const names = ['Genesis', 'First Halving', 'Second Halving', 'Third Halving', 'Final Stage'];
    return names[stage] || 'Unknown';
  },

  showLoading(element, show = true) {
    if (!element) return;
    element.classList.toggle('loading', show);
    element.disabled = show;
  },

  generateDeviceId() {
    let id = localStorage.getItem('rcoin_device_id');
    if (!id) {
      id = 'dev_' + crypto.randomUUID();
      localStorage.setItem('rcoin_device_id', id);
    }
    return id;
  }
};
