'use client';

import { useEffect, useState, memo } from 'react';
import { useAuth } from '@/contexts/AuthContext';
import { AdminError } from '@/components/AdminError';
import { useRouter } from 'next/navigation';
import { api, AdminStats, AdminUser, AdminRoom } from '@/lib/api';
import Link from 'next/link';

const StatCard = memo(function StatCard({
  icon,
  label,
  value,
  subValue,
  gradient,
}: {
  icon: string;
  label: string;
  value: number;
  subValue?: string;
  gradient: string;
}) {
  return (
    <div className="card-cute p-4">
      <div className="flex items-center gap-3">
        <div className={`w-10 h-10 rounded-xl flex items-center justify-center text-xl ${gradient}`}>
          {icon}
        </div>
        <div>
          <p className="text-2xl font-bold">{value.toLocaleString()}</p>
          <p className="text-sm text-[var(--text-muted)]">{label}</p>
          {subValue && <p className="text-xs text-green-400 mt-0.5">{subValue}</p>}
        </div>
      </div>
    </div>
  );
});

const RecentUser = memo(function RecentUser({ user }: { user: AdminUser }) {
  return (
    <div className="flex items-center justify-between p-2.5 rounded-lg bg-[var(--input-bg)]">
      <div className="flex items-center gap-2.5">
        <div className="w-8 h-8 rounded-full bg-gradient-to-br from-purple-500 to-cyan-500 flex items-center justify-center text-sm">
          👤
        </div>
        <div>
          <p className="text-sm font-medium">{user.username}</p>
          <p className="text-xs text-[var(--text-muted)]">{user.email}</p>
        </div>
      </div>
      <span className={`text-xs px-2 py-0.5 rounded-full ${
        user.role === 'admin' ? 'bg-yellow-500/20 text-yellow-400' :
        user.status === 'banned' ? 'bg-red-500/20 text-red-400' :
        'bg-green-500/20 text-green-400'
      }`}>
        {user.role === 'admin' ? '管理员' : user.status === 'banned' ? '已封禁' : '正常'}
      </span>
    </div>
  );
});

const RecentRoom = memo(function RecentRoom({ room }: { room: AdminRoom }) {
  return (
    <div className="flex items-center justify-between p-2.5 rounded-lg bg-[var(--input-bg)]">
      <div className="flex items-center gap-2.5">
        <div className="w-8 h-8 rounded-lg bg-gradient-to-br from-cyan-500 to-blue-500 flex items-center justify-center text-sm">
          {room.is_public ? '🌐' : '🔒'}
        </div>
        <div>
          <p className="text-sm font-medium">{room.name}</p>
          <p className="text-xs text-[var(--text-muted)]">房主: {room.owner_name}</p>
        </div>
      </div>
      <span className="text-xs text-[var(--text-muted)]">
        👥 {room.member_count}/{room.max_members}
      </span>
    </div>
  );
});

const MENU_ITEMS = [
  { href: '/admin/users', icon: '👥', label: '用户管理', desc: '管理所有用户' },
  { href: '/admin/rooms', icon: '🏠', label: '房间管理', desc: '管理所有房间' },
  { href: '/admin/logs', icon: '📋', label: '操作日志', desc: '查看管理操作' },
] as const;

export default function AdminPage() {
  const { user, isLoading, isAdmin } = useAuth();
  const router = useRouter();
  const [stats, setStats] = useState<AdminStats | null>(null);
  const [recentUsers, setRecentUsers] = useState<AdminUser[]>([]);
  const [recentRooms, setRecentRooms] = useState<AdminRoom[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<number | null>(null);

  useEffect(() => {
    if (!isLoading && !user) router.push('/');
    if (!isLoading && user && !isAdmin) router.push('/dashboard');
  }, [user, isLoading, isAdmin, router]);

  useEffect(() => {
    if (!isAdmin) return;
    let cancelled = false;
    Promise.all([
      api.adminGetStats(),
      api.adminGetUsers(1, 5),
      api.adminGetRooms(1, 5),
    ]).then(([statsRes, usersRes, roomsRes]) => {
      if (cancelled) return;
      const failed = [statsRes, usersRes, roomsRes].find(result => !result.success || !result.data);
      if (failed) setError(failed.status ?? 0);
      if (statsRes.success && statsRes.data) setStats(statsRes.data);
      if (usersRes.success && usersRes.data) setRecentUsers(usersRes.data.users);
      if (roomsRes.success && roomsRes.data) setRecentRooms(roomsRes.data.rooms);
      setLoading(false);
    });
    return () => { cancelled = true; };
  }, [isAdmin]);

  if (isLoading || !user || !isAdmin) {
    return (
      <div className="h-screen flex items-center justify-center">
        <div className="loader-cute w-6 h-6" />
      </div>
    );
  }

  if (error !== null) return <AdminError status={error} />;
  return (
    <div className="p-4">
      {/* Header */}
      <div className="mb-4">
        <h1 className="text-lg font-bold bg-gradient-to-r from-yellow-400 to-orange-400 bg-clip-text text-transparent">
          ⚙️ 管理后台
        </h1>
        <p className="text-xs text-[var(--text-muted)] mt-1">欢迎回来，管理员 {user.username}</p>
      </div>

      {loading ? (
        <div className="flex items-center justify-center py-12">
          <div className="loader-cute w-6 h-6" />
        </div>
      ) : (
        <>
          {/* Stats */}
          {stats && (
            <div className="grid grid-cols-2 md:grid-cols-4 gap-3 mb-4">
              <StatCard
                icon="👥"
                label="用户总数"
                value={stats.users.total}
                subValue={`今日+${stats.users.new_today}`}
                gradient="bg-purple-500/20"
              />
              <StatCard
                icon="🏠"
                label="房间总数"
                value={stats.rooms.total}
                subValue={`${stats.rooms.active} 活跃`}
                gradient="bg-cyan-500/20"
              />
              <StatCard
                icon="💬"
                label="消息总数"
                value={stats.messages.total}
                subValue={`今日+${stats.messages.today}`}
                gradient="bg-green-500/20"
              />
              <StatCard
                icon="🐾"
                label="宠物总数"
                value={stats.pets.total}
                gradient="bg-pink-500/20"
              />
            </div>
          )}

          {/* Quick Actions */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-3 mb-4">
            {MENU_ITEMS.map(item => (
              <Link
                key={item.href}
                href={item.href}
                className="card-cute p-4 hover:scale-[1.02] transition-transform"
              >
                <div className="flex items-center gap-3">
                  <span className="text-2xl">{item.icon}</span>
                  <div>
                    <p className="font-medium">{item.label}</p>
                    <p className="text-xs text-[var(--text-muted)]">{item.desc}</p>
                  </div>
                </div>
              </Link>
            ))}
          </div>

          {/* Recent Items */}
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {/* Recent Users */}
            <div className="card-cute p-4">
              <div className="flex items-center justify-between mb-3">
                <h2 className="text-sm font-bold text-gray-300">👤 最新用户</h2>
                <Link href="/admin/users" className="text-xs text-purple-400 hover:text-purple-300">
                  查看全部 →
                </Link>
              </div>
              {recentUsers.length === 0 ? (
                <p className="text-center text-[var(--text-muted)] text-sm py-4">暂无数据</p>
              ) : (
                <div className="space-y-2">
                  {recentUsers.map(u => <RecentUser key={u.id} user={u} />)}
                </div>
              )}
            </div>

            {/* Recent Rooms */}
            <div className="card-cute p-4">
              <div className="flex items-center justify-between mb-3">
                <h2 className="text-sm font-bold text-gray-300">🏠 最新房间</h2>
                <Link href="/admin/rooms" className="text-xs text-purple-400 hover:text-purple-300">
                  查看全部 →
                </Link>
              </div>
              {recentRooms.length === 0 ? (
                <p className="text-center text-[var(--text-muted)] text-sm py-4">暂无数据</p>
              ) : (
                <div className="space-y-2">
                  {recentRooms.map(r => <RecentRoom key={r.id} room={r} />)}
                </div>
              )}
            </div>
          </div>
        </>
      )}
    </div>
  );
}
