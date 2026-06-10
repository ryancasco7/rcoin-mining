/**
 * RCoin Mining - Device & Browser Fingerprinting
 */

const Fingerprint = {
  async generate() {
    const components = await this.collectComponents();
    const hash = await this.hash(JSON.stringify(components));
    return { fingerprint: hash, components };
  },

  async collectComponents() {
    const canvas = this.getCanvasFingerprint();
    const webgl = this.getWebGLFingerprint();
    return {
      userAgent: navigator.userAgent,
      language: navigator.language,
      platform: navigator.platform,
      screenResolution: `${screen.width}x${screen.height}`,
      colorDepth: screen.colorDepth,
      timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
      canvas,
      webgl,
      hardwareConcurrency: navigator.hardwareConcurrency,
      deviceMemory: navigator.deviceMemory,
      touchSupport: 'ontouchstart' in window,
      deviceId: Utils.generateDeviceId()
    };
  },

  getCanvasFingerprint() {
    try {
      const canvas = document.createElement('canvas');
      const ctx = canvas.getContext('2d');
      ctx.textBaseline = 'top';
      ctx.font = '14px Arial';
      ctx.fillText('RCoin fingerprint', 2, 2);
      return canvas.toDataURL().slice(-50);
    } catch {
      return 'unavailable';
    }
  },

  getWebGLFingerprint() {
    try {
      const canvas = document.createElement('canvas');
      const gl = canvas.getContext('webgl') || canvas.getContext('experimental-webgl');
      if (!gl) return 'unavailable';
      const debugInfo = gl.getExtension('WEBGL_debug_renderer_info');
      return debugInfo
        ? gl.getParameter(debugInfo.UNMASKED_RENDERER_WEBGL)
        : 'unknown';
    } catch {
      return 'unavailable';
    }
  },

  async hash(str) {
    const encoder = new TextEncoder();
    const data = encoder.encode(str);
    const hashBuffer = await crypto.subtle.digest('SHA-256', data);
    return Array.from(new Uint8Array(hashBuffer))
      .map(b => b.toString(16).padStart(2, '0'))
      .join('');
  },

  async registerDevice(userId) {
    const sb = getSupabase();
    if (!sb || !userId) return;

    const { fingerprint, components } = await this.generate();

    const { data: existing } = await sb
      .from('device_tracking')
      .select('id, user_id')
      .eq('device_fingerprint', fingerprint)
      .neq('user_id', userId)
      .limit(1);

    if (existing && existing.length > 0) {
      await sb.from('activity_logs').insert({
        user_id: userId,
        action: 'duplicate_device_detected',
        details: { fingerprint: fingerprint.slice(0, 16), other_user: existing[0].user_id }
      });
    }

    await sb.from('device_tracking').upsert({
      user_id: userId,
      device_fingerprint: fingerprint,
      browser_fingerprint: components.canvas,
      user_agent: components.userAgent,
      last_seen: new Date().toISOString()
    }, { onConflict: 'device_fingerprint,user_id' });

    return fingerprint;
  }
};
