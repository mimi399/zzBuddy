'use client';

import { useState, useCallback, useEffect } from 'react';
import { useAuth } from '@/contexts/AuthContext';
import { useRouter } from 'next/navigation';
import { useTheme } from '@/contexts/ThemeContext';

export default function LoginPage() {
  const [isLogin, setIsLogin] = useState(true);
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [username, setUsername] = useState('');
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);
  const { login, register, user, isLoading } = useAuth();
  const router = useRouter();
  const { theme, setTheme, themes } = useTheme();

  // 如果已登录，跳转到 dashboard
  useEffect(() => {
    if (!isLoading && user) {
      router.replace('/dashboard');
    }
  }, [user, isLoading, router]);

  const handleSubmit = useCallback(async (e: React.FormEvent) => {
    e.preventDefault();
    setError('');
    setLoading(true);

    try {
      if (isLogin) {
        const result = await login(email, password);
        if (!result.success) {
          setError(result.error || '登录失败');
        }
      } else {
        const result = await register(username, email, password);
        if (result.success) {
          setError('');
          setIsLogin(true);
          alert('注册成功！请登录');
        } else {
          setError(result.error || '注册失败');
        }
      }
    } catch {
      setError('发生错误');
    } finally {
      setLoading(false);
    }
  }, [isLogin, email, password, username, login, register]);

  // 显示加载状态
  if (isLoading) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[var(--background)]">
        <div className="loader-cute w-8 h-8" />
      </div>
    );
  }

  // 如果已登录，不渲染登录页面
  if (user) {
    return null;
  }

  return (
    <div
      className="min-h-screen flex items-center justify-center relative overflow-hidden"
      style={{ background: 'var(--background)', color: 'var(--foreground)' }}
    >
      {/* 主题切换按钮 - 横向排列 */}
      <div
        className="absolute top-4 right-4 z-20 flex gap-1.5 p-1.5 rounded-xl"
        style={{ background: 'var(--card-bg)', border: '1px solid var(--border-color)' }}
      >
        {themes.map((t) => (
          <button
            key={t.value}
            onClick={() => setTheme(t.value)}
            className={`w-9 h-9 rounded-lg flex items-center justify-center text-lg transition-all duration-200 ${
              theme === t.value ? 'scale-110 shadow-lg' : 'opacity-60 hover:opacity-100'
            }`}
            style={{
              background: theme === t.value ? 'var(--accent-primary)' : 'transparent',
              color: theme === t.value ? '#ffffff' : 'var(--text-muted)',
            }}
            title={t.label}
          >
            {t.icon}
          </button>
        ))}
      </div>

      {/* 背景装饰 */}
      <div className="absolute inset-0 overflow-hidden pointer-events-none">
        <div
          key={`glow-1-${theme}`}
          className="absolute top-1/4 left-1/4 w-48 h-48 rounded-full blur-3xl"
          style={{ background: 'var(--glow-purple)', opacity: 0.6 }}
        />
        <div
          key={`glow-2-${theme}`}
          className="absolute bottom-1/4 right-1/4 w-64 h-64 rounded-full blur-3xl"
          style={{ background: 'var(--glow-cyan)', opacity: 0.5 }}
        />
      </div>

      <div className="relative z-10 w-full max-w-sm px-4">
        <div className="card-cute p-5">
          {/* Logo & Title */}
          <div className="text-center mb-5">
            <div
              className="inline-flex items-center justify-center w-14 h-14 rounded-xl mb-3 shadow-lg"
              style={{ background: 'linear-gradient(135deg, var(--accent-primary), var(--accent-secondary))' }}
            >
              <span className="text-2xl">🐾</span>
            </div>
            <h1 className="text-2xl font-bold text-gradient">zzBuddy</h1>
            <p className="text-xs mt-1" style={{ color: 'var(--text-muted)' }}>✨ AI Pet Platform ✨</p>
          </div>

          {/* Tab Switcher */}
          <div
            className="flex mb-4 rounded-lg p-0.5"
            style={{ background: 'var(--input-bg)' }}
          >
            <button
              onClick={() => setIsLogin(true)}
              className="flex-1 py-1.5 rounded-md text-sm font-semibold transition-all duration-200"
              style={{
                background: isLogin ? 'linear-gradient(to right, var(--accent-primary), var(--accent-secondary))' : 'transparent',
                color: isLogin ? '#ffffff' : 'var(--text-muted)',
              }}
            >
              🚀 登录
            </button>
            <button
              onClick={() => setIsLogin(false)}
              className="flex-1 py-1.5 rounded-md text-sm font-semibold transition-all duration-200"
              style={{
                background: !isLogin ? 'linear-gradient(to right, var(--accent-secondary), var(--accent-primary))' : 'transparent',
                color: !isLogin ? '#ffffff' : 'var(--text-muted)',
              }}
            >
              ✨ 注册
            </button>
          </div>

          <form onSubmit={handleSubmit} className="space-y-3">
            {!isLogin && (
              <div className="space-y-1">
                <label className="block text-xs font-medium" style={{ color: 'var(--foreground)' }}>👤 用户名</label>
                <input
                  type="text"
                  value={username}
                  onChange={(e) => setUsername(e.target.value)}
                  className="w-full py-1.5 input-cute text-sm"
                  style={{ color: 'var(--foreground)' }}
                  placeholder="你的昵称"
                  minLength={3}
                  maxLength={50}
                  required={!isLogin}
                />
              </div>
            )}

            <div className="space-y-1">
              <label className="block text-xs font-medium" style={{ color: 'var(--foreground)' }}>📧 邮箱</label>
              <input
                type="email"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                className="w-full py-1.5 input-cute text-sm"
                style={{ color: 'var(--foreground)' }}
                placeholder="your@email.com"
                required
              />
            </div>

            <div className="space-y-1">
              <label className="block text-xs font-medium" style={{ color: 'var(--foreground)' }}>🔐 密码</label>
              <input
                type="password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                className="w-full py-1.5 input-cute text-sm"
                style={{ color: 'var(--foreground)' }}
                placeholder="••••••••"
                minLength={isLogin ? undefined : 6}
                required
              />
            </div>

            {error && (
              <div className="text-red-400 text-xs bg-red-500/10 border border-red-500/30 p-2 rounded-lg flex items-center gap-1.5">
                <span>⚠️</span>
                {error}
              </div>
            )}

            <button
              type="submit"
              disabled={loading}
              className="w-full py-2 btn-glow font-bold text-sm text-white disabled:opacity-50"
            >
              {loading ? (
                <span className="flex items-center justify-center gap-2">
                  <span className="loader-cute w-4 h-4 border-2" />
                  处理中...
                </span>
              ) : isLogin ? (
                '🎉 开始冒险'
              ) : (
                '🌟 创建账号'
              )}
            </button>
          </form>

          <div className="mt-4 text-center text-xs" style={{ color: 'var(--text-muted)' }}>
            {isLogin ? (
              <p>
                还没有账号？{' '}
                <button
                  type="button"
                  onClick={() => setIsLogin(false)}
                  className="font-medium hover:opacity-80"
                  style={{ color: 'var(--accent-primary)' }}
                >
                  立即注册
                </button>
              </p>
            ) : (
              <p>
                已有账号？{' '}
                <button
                  type="button"
                  onClick={() => setIsLogin(true)}
                  className="font-medium hover:opacity-80"
                  style={{ color: 'var(--accent-secondary)' }}
                >
                  马上登录
                </button>
              </p>
            )}
          </div>
        </div>

        <p className="text-center text-xs mt-4" style={{ color: 'var(--text-muted)' }}>
          🌈 和 AI 宠物一起探索无限可能 🌈
        </p>
      </div>
    </div>
  );
}
