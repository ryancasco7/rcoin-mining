/**
 * RCoin Mining - Tasks & Missions
 */

const Tasks = {
  async getAll() {
    const { data } = await getSupabase()
      .from('tasks')
      .select('*')
      .eq('enabled', true)
      .order('sort_order');

    return data || [];
  },

  async getCompletions() {
    const user = await Auth.getCurrentUser();
    if (!user) return [];

    const { data } = await getSupabase()
      .from('task_completions')
      .select('task_id')
      .eq('user_id', user.id);

    return (data || []).map(c => c.task_id);
  },

  async completeTask(taskId) {
    const user = await Auth.getCurrentUser();
    if (!user) throw new Error('Not authenticated');

    const completions = await this.getCompletions();
    if (completions.includes(taskId)) throw new Error('Task already completed');

    const { data: task } = await getSupabase()
      .from('tasks')
      .select('*')
      .eq('id', taskId)
      .single();

    if (!task) throw new Error('Task not found');

    const sb = getSupabase();
    await sb.from('task_completions').insert({
      user_id: user.id,
      task_id: taskId,
      reward_claimed: task.reward_amount
    });

    const profile = await Auth.getProfile();
    const newBalance = Number(profile.balance) + Number(task.reward_amount);

    await sb.from('profiles').update({
      balance: newBalance,
      lifetime_earnings: Number(profile.lifetime_earnings) + Number(task.reward_amount)
    }).eq('id', user.id);

    await sb.from('mining_transactions').insert({
      user_id: user.id,
      amount: task.reward_amount,
      type: 'task',
      description: `Task: ${task.title}`,
      balance_after: newBalance
    });

    await sb.from('notifications').insert({
      user_id: user.id,
      type: 'reward_claimed',
      title: 'Task Completed!',
      message: `You earned ${task.reward_amount} RCoins for "${task.title}"`
    });

    return task;
  },

  getTaskIcon(type) {
    const icons = {
      invite_friends: '👥',
      daily_login: '📅',
      complete_profile: '👤',
      join_community: '💬',
      follow_social: '📱',
      watch_video: '🎬',
      promotional: '🎯',
      custom: '📋'
    };
    return icons[type] || '📋';
  },

  async renderTaskList(container) {
    const [tasks, completions] = await Promise.all([this.getAll(), this.getCompletions()]);
    if (!container) return;

    if (!tasks.length) {
      container.innerHTML = '<p class="empty-state">No tasks available</p>';
      return;
    }

    container.innerHTML = tasks.map(task => {
      const done = completions.includes(task.id);
      return `
        <div class="task-item glass-card ${done ? 'completed' : ''}">
          <div class="task-icon">${this.getTaskIcon(task.task_type)}</div>
          <div class="task-info">
            <strong>${Utils.escapeHtml(task.title)}</strong>
            <p>${Utils.escapeHtml(task.description || '')}</p>
            <span class="task-reward">+${task.reward_amount} RC</span>
          </div>
          ${done
            ? '<span class="badge badge-success">Done</span>'
            : `<button class="btn btn-primary btn-sm" onclick="Tasks.handleComplete('${task.id}', '${task.external_url || ''}')">Complete</button>`}
        </div>
      `;
    }).join('');
  },

  async handleComplete(taskId, externalUrl) {
    if (externalUrl) window.open(externalUrl, '_blank');
    try {
      const task = await this.completeTask(taskId);
      Toast.show(`Earned ${task.reward_amount} RCoins!`, 'success');
      const container = document.getElementById('tasks-list');
      if (container) this.renderTaskList(container);
    } catch (err) {
      Toast.show(err.message, 'error');
    }
  }
};
