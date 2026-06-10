/**
 * RCoin Mining - Authentication Module
 */

const Auth = {
  async init() {
    initSupabase();
    const { data: { session } } = await getSupabase().auth.getSession();
    return session;
  },

  async register({ fullName, username, email, password, referralCode }) {
    const sb = getSupabase();

    const { data: existingUser } = await sb
      .from('profiles')
      .select('id')
      .or(`email.eq.${email},username.eq.${username}`)
      .limit(1);

    if (existingUser && existingUser.length > 0) {
      throw new Error('Email or username already exists');
    }

    const { data, error } = await sb.auth.signUp({
      email,
      password,
      options: {
        data: {
          full_name: fullName,
          username: username.toLowerCase(),
          referral_code: referralCode ? referralCode.toUpperCase() : null
        },
        emailRedirectTo: `${window.location.origin}/login.html?verified=true`
      }
    });

    if (error) throw error;
    return data;
  },

  async login(email, password, remember = true) {
    const sb = getSupabase();
    const { data, error } = await sb.auth.signInWithPassword({ email, password });
    if (error) throw error;

    if (data.user) {
      await this.postLogin(data.user.id);
    }
    return data;
  },

  async postLogin(userId) {
    const sb = getSupabase();

    await sb.rpc('check_daily_login', { p_user_id: userId });
    await sb.rpc('process_user_mining', { p_user_id: userId });
    await sb.rpc('check_referral_qualifications');

    const { data: { user } } = await sb.auth.getUser();
    if (user?.email_confirmed_at) {
      const { data: profile } = await sb
        .from('profiles')
        .select('email_verified')
        .eq('id', userId)
        .single();

      if (profile && !profile.email_verified) {
        await sb.rpc('grant_verification_bonus', { p_user_id: userId });
      }
    }

    await Fingerprint.registerDevice(userId);

    await sb.from('activity_logs').insert({
      user_id: userId,
      action: 'login',
      details: { timestamp: new Date().toISOString() }
    });
  },

  async logout() {
    const sb = getSupabase();
    const { error } = await sb.auth.signOut();
    if (error) throw error;
    window.location.href = '/login.html';
  },

  async resetPassword(email) {
    const sb = getSupabase();
    const { error } = await sb.auth.resetPasswordForEmail(email, {
      redirectTo: `${window.location.origin}/login.html?reset=true`
    });
    if (error) throw error;
  },

  async updatePassword(newPassword) {
    const sb = getSupabase();
    const { error } = await sb.auth.updateUser({ password: newPassword });
    if (error) throw error;
  },

  async getCurrentUser() {
    const sb = getSupabase();
    const { data: { user } } = await sb.auth.getUser();
    return user;
  },

  async getProfile(userId) {
    const sb = getSupabase();
    const id = userId || (await this.getCurrentUser())?.id;
    if (!id) return null;

    const { data, error } = await sb
      .from('profiles')
      .select('*')
      .eq('id', id)
      .single();

    if (error) throw error;
    return data;
  },

  async requireAuth(redirectTo = '/login.html') {
    const session = await this.init();
    if (!session) {
      window.location.href = redirectTo;
      return null;
    }
    return session;
  },

  async requireAdmin(redirectTo = '/dashboard.html') {
    const session = await this.requireAuth();
    if (!session) return null;

    const profile = await this.getProfile();
    if (!profile?.is_admin) {
      window.location.href = redirectTo;
      return null;
    }
    return session;
  },

  async updateProfile(updates) {
    const user = await this.getCurrentUser();
    if (!user) throw new Error('Not authenticated');

    const sb = getSupabase();
    const sanitized = {};
    if (updates.full_name) sanitized.full_name = Utils.sanitizeInput(updates.full_name);
    if (updates.username) sanitized.username = Utils.sanitizeInput(updates.username).toLowerCase();
    if (updates.avatar_url) sanitized.avatar_url = updates.avatar_url;
    if (updates.profile_complete !== undefined) sanitized.profile_complete = updates.profile_complete;

    const { data, error } = await sb
      .from('profiles')
      .update(sanitized)
      .eq('id', user.id)
      .select()
      .single();

    if (error) throw error;
    return data;
  },

  async uploadAvatar(file) {
    const user = await this.getCurrentUser();
    if (!user) throw new Error('Not authenticated');

    if (file.size > RCOIN_CONFIG.storage.maxAvatarSize) {
      throw new Error('File too large (max 2MB)');
    }

    const ext = file.name.split('.').pop();
    const path = `${user.id}/avatar.${ext}`;
    const sb = getSupabase();

    const { error: uploadError } = await sb.storage
      .from(RCOIN_CONFIG.storage.avatarBucket)
      .upload(path, file, { upsert: true });

    if (uploadError) throw uploadError;

    const { data: { publicUrl } } = sb.storage
      .from(RCOIN_CONFIG.storage.avatarBucket)
      .getPublicUrl(path);

    await this.updateProfile({ avatar_url: publicUrl, profile_complete: true });
    return publicUrl;
  }
};
