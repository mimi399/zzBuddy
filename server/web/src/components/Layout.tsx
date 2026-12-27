'use client';

import { useState, memo } from 'react';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useAuth } from '@/contexts/AuthContext';
import { ThemeToggle } from '@/contexts/ThemeContext';

const NAV_ITEMS = [
  { href: '/dashboard', label: '主页', icon: '🏠' },
  { href: '/plaza', label: '广场', icon: '🌟' },
  { href: '/rooms', label: '房间', icon: '💬' },
  { href: '/friends', label: '好友', icon: '👥' },
  { href: '/llm', label: 'AI', icon: '🤖' },
] as const;

const ADMIN_ITEM = { href: '/admin', label: '管理', icon: '⚙️' };

const NavItem = memo(function NavItem({
  href,
  icon,
  label,
  isActive,
  collapsed,
}: {
  href: string;
  icon: string;
  label: string;
  isActive: boolean;
  collapsed: boolean;
}) {
  return (
    <Link
      href={href}
      className={`flex items-center gap-2 px-2.5 py-1.5 rounded-lg transition-all ${
        isActive
          ? 'bg-[var(--accent-primary)]/20 text-white'
          : 'text-[var(--text-muted)] hover:text-white hover:bg-white/5'
      } ${collapsed ? 'justify-center' : ''}`}
      title={collapsed ? label : undefined}
    >
      <span className="text-base">{icon}</span>
      {!collapsed && <span className="text-sm font-medium">{label}</span>}
    </Link>
  );
});

export function Layout({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const [collapsed, setCollapsed] = useState(false);
  const { isAdmin } = useAuth();

  // 登录页面不显示侧边栏
  if (pathname === '/') {
    return <>{children}</>;
  }

  const sidebarWidth = collapsed ? 56 : 200;
  const isAdminPage = pathname.startsWith('/admin');

  return (
    <div className="min-h-screen flex bg-[var(--background)]">
      {/* Sidebar */}
      <aside
        className="fixed h-full z-40 flex flex-col border-r backdrop-blur-sm"
        style={{
          width: sidebarWidth,
          background: 'var(--sidebar-bg)',
          borderColor: 'var(--border-color)',
        }}
      >
        {/* Logo */}
        <div className="p-3 border-b" style={{ borderColor: 'var(--border-color)' }}>
          <Link
            href="/dashboard"
            className={`flex items-center gap-2.5 ${collapsed ? 'justify-center' : ''}`}
          >
            <div className="w-9 h-9 rounded-xl bg-gradient-to-br from-purple-500 to-cyan-500 flex items-center justify-center text-lg flex-shrink-0 shadow-lg">
              🐾
            </div>
            {!collapsed && (
              <span className="text-base font-bold bg-gradient-to-r from-purple-400 to-cyan-400 bg-clip-text text-transparent">
                zzBuddy
              </span>
            )}
          </Link>
        </div>

        {/* Navigation */}
        <nav className="flex-1 p-2 space-y-1">
          {NAV_ITEMS.map((item) => (
            <NavItem
              key={item.href}
              {...item}
              isActive={pathname === item.href}
              collapsed={collapsed}
            />
          ))}
          {isAdmin && (
            <>
              <div className="divider-cute my-2" />
              <NavItem
                {...ADMIN_ITEM}
                isActive={isAdminPage}
                collapsed={collapsed}
              />
            </>
          )}
        </nav>

        {/* Bottom actions */}
        <div className="p-1.5 border-t space-y-0.5" style={{ borderColor: 'var(--border-color)' }}>
          <ThemeToggle collapsed={collapsed} />
          <button
            onClick={() => setCollapsed(!collapsed)}
            className={`w-full flex items-center gap-2 px-2.5 py-1.5 rounded-lg bg-[var(--input-bg)] hover:bg-[var(--card-bg-alt)] text-[var(--text-muted)] hover:text-white transition-colors text-sm ${collapsed ? 'justify-center' : ''}`}
          >
            <span className={`transform transition-transform text-xs ${collapsed ? 'rotate-180' : ''}`}>
              ◀
            </span>
            {!collapsed && <span>收起</span>}
          </button>
        </div>
      </aside>

      {/* Main */}
      <main
        className="flex-1 min-h-screen overflow-auto"
        style={{ marginLeft: sidebarWidth }}
      >
        {children}
      </main>
    </div>
  );
}
