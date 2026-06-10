/**
 * RCoin Mining - Security & Rate Limiting
 */

const Security = {
  rateLimits: new Map(),

  checkRateLimit(key, maxAttempts = 5, windowMs = 60000) {
    const now = Date.now();
    const record = this.rateLimits.get(key) || { count: 0, resetAt: now + windowMs };

    if (now > record.resetAt) {
      record.count = 0;
      record.resetAt = now + windowMs;
    }

    record.count++;
    this.rateLimits.set(key, record);

    if (record.count > maxAttempts) {
      throw new Error('Too many attempts. Please try again later.');
    }
  },

  async logActivity(action, details = {}) {
    const user = await Auth.getCurrentUser();
    await getSupabase().from('activity_logs').insert({
      user_id: user?.id || null,
      action,
      details
    });
  },

  async trackIP(action) {
    try {
      const user = await Auth.getCurrentUser();
      await getSupabase().from('ip_tracking').insert({
        user_id: user?.id || null,
        ip_address: '0.0.0.0',
        action
      });
    } catch {
      // IP tracking is best-effort from client side
    }
  },

  validateForm(formData, rules) {
    const errors = {};
    for (const [field, rule] of Object.entries(rules)) {
      const value = formData[field];
      if (rule.required && !value) {
        errors[field] = `${field} is required`;
      }
      if (rule.minLength && value?.length < rule.minLength) {
        errors[field] = `Minimum ${rule.minLength} characters`;
      }
      if (rule.pattern && value && !rule.pattern.test(value)) {
        errors[field] = rule.message || 'Invalid format';
      }
    }
    return errors;
  },

  sanitizeObject(obj) {
    const clean = {};
    for (const [key, value] of Object.entries(obj)) {
      clean[key] = typeof value === 'string' ? Utils.sanitizeInput(value) : value;
    }
    return clean;
  }
};
