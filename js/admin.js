/**
 * RCoin Mining - Admin Dashboard Module
 */

const Admin = {
  async getAnalytics() {
    const sb = getSupabase();
    const [settings, users, todayUsers, referrals] = await Promise.all([
      sb.from('system_settings').select('*').limit(1).single(),
      sb.from('profiles').select('id', { count: 'exact', head: true }),
      sb.from('profiles').select('id', { count: 'exact', head: true })
        .gte('created_at', new Date().toISOString().split('T')[0]),
      sb.from('referrals').select('id', { count: 'exact', head: true })
    ]);

    const { count: activeUsers } = await sb
      .from('profiles')
      .select('id', { count: 'exact', head: true })
      .eq('mining_status', 'active');

    return {
      totalUsers: users.count || 0,
      activeUsers: activeUsers || 0,
      todayRegistrations: todayUsers.count || 0,
      totalReferrals: referrals.count || 0,
      totalSupply: settings.data?.total_supply || 0,
      totalMined: settings.data?.total_mined || 0,
      remainingSupply: (settings.data?.total_supply || 0) - (settings.data?.total_mined || 0),
      halvingStage: settings.data?.current_halving_stage || 0,
      miningEnabled: settings.data?.mining_enabled,
      withdrawalsEnabled: settings.data?.withdrawals_enabled
    };
  },

  async getUsers(search = '', page = 0, limit = 20) {
    let query = getSupabase()
      .from('profiles')
      .select('*', { count: 'exact' })
      .order('created_at', { ascending: false })
      .range(page * limit, (page + 1) * limit - 1);

    if (search) {
      query = query.or(`username.ilike.%${search}%,email.ilike.%${search}%`);
    }

    const { data, count, error } = await query;
    if (error) throw error;
    return { users: data || [], total: count || 0 };
  },

  async updateUser(userId, updates) {
    const sb = getSupabase();
    const admin = await Auth.getProfile();

    const { data, error } = await sb
      .from('profiles')
      .update(updates)
      .eq('id', userId)
      .select()
      .single();

    if (error) throw error;

    await sb.from('admin_logs').insert({
      admin_id: admin.id,
      action: 'update_user',
      target_user_id: userId,
      details: updates
    });

    return data;
  },

  async updateSettings(updates) {
    const sb = getSupabase();
    const admin = await Auth.getProfile();

    const { data: settings } = await sb.from('system_settings').select('id').limit(1).single();

    const { data, error } = await sb
      .from('system_settings')
      .update({ ...updates, updated_by: admin.id, updated_at: new Date().toISOString() })
      .eq('id', settings.id)
      .select()
      .single();

    if (error) throw error;

    await sb.from('admin_logs').insert({
      admin_id: admin.id,
      action: 'update_settings',
      details: updates
    });

    return data;
  },

  async getAnnouncements() {
    const { data } = await getSupabase()
      .from('announcements')
      .select('*')
      .order('created_at', { ascending: false });
    return data || [];
  },

  async createAnnouncement(announcement) {
    const admin = await Auth.getProfile();
    const { data, error } = await getSupabase()
      .from('announcements')
      .insert({ ...announcement, created_by: admin.id })
      .select()
      .single();
    if (error) throw error;
    return data;
  },

  async getEvents() {
    const { data } = await getSupabase()
      .from('events')
      .select('*')
      .order('created_at', { ascending: false });
    return data || [];
  },

  async createEvent(event) {
    const admin = await Auth.getProfile();
    const { data, error } = await getSupabase()
      .from('events')
      .insert({ ...event, created_by: admin.id })
      .select()
      .single();
    if (error) throw error;
    return data;
  },

  async getTasks() {
    const { data } = await getSupabase()
      .from('tasks')
      .select('*')
      .order('sort_order');
    return data || [];
  },

  async saveTask(task) {
    const sb = getSupabase();
    if (task.id) {
      const { data, error } = await sb.from('tasks').update(task).eq('id', task.id).select().single();
      if (error) throw error;
      return data;
    }
    const { data, error } = await sb.from('tasks').insert(task).select().single();
    if (error) throw error;
    return data;
  },

  async deleteTask(id) {
    await getSupabase().from('tasks').delete().eq('id', id);
  },

  async getWithdrawals(status) {
    let query = getSupabase()
      .from('withdrawals')
      .select('*, user:user_id(username, email)')
      .order('created_at', { ascending: false });

    if (status) query = query.eq('status', status);
    const { data } = await query;
    return data || [];
  },

  logAction(action, targetUserId, details) {
    return Auth.getProfile().then(admin =>
      getSupabase().from('admin_logs').insert({
        admin_id: admin.id,
        action,
        target_user_id: targetUserId,
        details
      })
    );
  }
};
