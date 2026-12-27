'use client';

import { createContext, useContext, useState, useEffect, useCallback, useSyncExternalStore, ReactNode } from 'react';
import { api, User } from '@/lib/api';

interface AuthContextType {
  user: User | null;
  token: string | null;
  isLoading: boolean;
  isAdmin: boolean;
  login: (email: string, password: string) => Promise<{ success: boolean; error?: string }>;
  register: (username: string, email: string, password: string) => Promise<{ success: boolean; error?: string }>;
  logout: () => void;
}

const AuthContext = createContext<AuthContextType | null>(null);

// During prerender and hydration the browser's storage is still unknown.
const getServerToken = () => undefined;

export function AuthProvider({ children }: { children: ReactNode }) {
  const token = useSyncExternalStore(api.subscribeToken, api.getToken, getServerToken);
  const [session, setSession] = useState<{ token: string; user: User } | null>(null);
  const [failedToken, setFailedToken] = useState<string | null>(null);
  const user = token && session?.token === token ? session.user : null;
  const isLoading = token === undefined || (!!token && !user);

  useEffect(() => {
    if (!token || user || failedToken === token) return;
    const controller = new AbortController();
    api.getMe(controller.signal).then((result) => {
      if (controller.signal.aborted || api.getToken() !== token) return;
      if (result.success && result.data?.id) {
        setSession({ token, user: result.data });
      } else if (result.status === 404 || result.status === 403) {
        api.setToken(null);
      } else {
        // A temporary backend outage shouldn't erase saved credentials.
        setFailedToken(token);
      }
    });
    return () => controller.abort();
  }, [token, user, failedToken]);

  // Memoized login function
  const login = useCallback(async (email: string, password: string) => {
    const result = await api.login(email, password);
    if (result.success && result.data?.token && result.data.user?.id) {
      if (api.getToken()) return { success: false, error: '登录状态已更改' };
      setSession(result.data);
      api.setToken(result.data.token);
      return { success: true };
    }
    return { success: false, error: result.error };
  }, []);

  // Memoized register function
  const register = useCallback(async (username: string, email: string, password: string) => {
    const result = await api.register(username, email, password);
    if (result.success) {
      return { success: true };
    }
    return { success: false, error: result.error };
  }, []);

  // Memoized logout function
  const logout = useCallback(() => {
    void api.logout();
    setSession(null);
    setFailedToken(null);
  }, []);

  if (token && token === failedToken && !user) {
    return (
      <div role="alert" className="min-h-screen flex flex-col items-center justify-center gap-3">
        <p>暂时无法恢复登录状态，请检查网络或稍后重试。</p>
        <div className="flex gap-4">
          <button onClick={() => setFailedToken(null)} className="btn-glow px-3 py-1.5">重试</button>
          <button onClick={logout}>退出登录</button>
        </div>
      </div>
    );
  }

  const contextValue = {
    user,
    token: token ?? null,
    isLoading,
    isAdmin: user?.role === 'admin',
    login,
    register,
    logout,
  };

  return (
    <AuthContext.Provider key={user?.id} value={contextValue}>
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const context = useContext(AuthContext);
  if (!context) {
    throw new Error('useAuth must be used within an AuthProvider');
  }
  return context;
}
