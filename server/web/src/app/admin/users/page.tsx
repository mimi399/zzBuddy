'use client';

import { useEffect, useState, useCallback, memo } from 'react';
import { useAuth } from '@/contexts/AuthContext';
import { AdminError } from '@/components/AdminError';
import { useRouter } from 'next/navigation';
import { api, AdminUser } from '@/lib/api';
import Link from 'next/link';

const UserRow = memo(function UserRow({
  user,
  onBan,
  onUnban,
  onDelete,
  onRoleChange,
}: {
  user: AdminUser;
  onBan: (id: string) => void;
  onUnban: (id: string) => void;
  onDelete: (id: string) => void;
  onRoleChange: (id: string, role: 'user' | 'admin') => void;
}) {
  const [showActions, setShowActions] = useState(false);

  return (
    <div className="flex items-center justify-between p-3 rounded-lg bg-[var(--input-bg)] hover:bg-[var(--card-bg-alt)] transition-colors">
      <div className="flex items-center gap-3 flex-1 min-w-0">
        <div className="w-10 h-10 rounded-full bg-gradient-to-br from-purple-500 to-cyan-500 flex items-center justify-center flex-shrink-0">
          👤
        </div>
        <div className="flex-1 min-w-0">
          <div className="flex items-center gap-2">
            <p className="font-medium truncate">{user.username}</p>
            <span className={`text-xs px-2 py-0.5 rounded-full flex-shrink-0 ${
              user.role === 'admin' ? 'bg-yellow-500/20 text-yellow-400' :
              user.status === 'banned' ? 'bg-red-500/20 text-red-400' :
              user.status === 'suspended' ? 'bg-orange-500/20 text-orange-400' :
              'bg-green-500/20 text-green-400'
            }`}>
              {user.role === 'admin' ? '管理员' : user.status === 'banned' ? '已封禁' : user.status === 'suspended' ? '已停用' : '正常'}
            </span>
          </div>
          <p className="text-xs text-[var(--text-muted)] truncate">{user.email}</p>
          <div className="flex items-center gap-3 mt-0.5 text-xs text-[var(--text-muted)]">
            <span>宠物: {user.pet_count}</span>
            <span>好友: {user.friend_count}</span>
            {user.last_login && <span>登录: {new Date(user.last_login).toLocaleDateString()}</span>}
          </div>
        </div>
      </div>
      <div className="relative">
        <button
          onClick={() => setShowActions(!showActions)}
          className="p-2 rounded-lg hover:bg-white/10 text-[var(--text-muted)] hover:text-white transition-colors"
        >
          ⋮
        </button>
        {showActions && (
          <>
            <div className="fixed inset-0 z-40" onClick={() => setShowActions(false)} />
            <div className="absolute right-0 top-full mt-1 w-36 bg-[var(--card-bg)] border border-[var(--border-color)] rounded-lg shadow-lg z-50 overflow-hidden">
              {user.role === 'user' && (
                <button
                  onClick={() => { onRoleChange(user.id, 'admin'); setShowActions(false); }}
                  className="w-full px-3 py-2 text-left text-sm hover:bg-white/5 flex items-center gap-2"
                >
                  ⭐ 设为管理员
                </button>
              )}
              {user.role === 'admin' && (
                <button
                  onClick={() => { onRoleChange(user.id, 'user'); setShowActions(false); }}
                  className="w-full px-3 py-2 text-left text-sm hover:bg-white/5 flex items-center gap-2"
                >
                  👤 取消管理员
                </button>
              )}
              {user.status !== 'banned' ? (
                <button
                  onClick={() => { onBan(user.id); setShowActions(false); }}
                  className="w-full px-3 py-2 text-left text-sm hover:bg-white/5 flex items-center gap-2 text-orange-400"
                >
                  🚫 封禁用户
                </button>
              ) : (
                <button
                  onClick={() => { onUnban(user.id); setShowActions(false); }}
                  className="w-full px-3 py-2 text-left text-sm hover:bg-white/5 flex items-center gap-2 text-green-400"
                >
                  ✅ 解除封禁
                </button>
              )}
              <button
                onClick={() => { onDelete(user.id); setShowActions(false); }}
                className="w-full px-3 py-2 text-left text-sm hover:bg-white/5 flex items-center gap-2 text-red-400"
              >
                🗑️ 删除用户
              </button>
            </div>
          </>
        )}
      </div>
    </div>
  );
});

export default function AdminUsersPage() {
  const { user, isLoading, isAdmin } = useAuth();
  const router = useRouter();
  const [users, setUsers] = useState<AdminUser[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<number | null>(null);
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [totalPages, setTotalPages] = useState(1);

  const [revision, setRevision] = useState(0);
  const fetchUsers = useCallback(() => setRevision(value => value + 1), []);

  useEffect(() => {
    if (!isLoading && !user) router.push('/');
    if (!isLoading && user && !isAdmin) router.push('/dashboard');
  }, [user, isLoading, isAdmin, router]);

  useEffect(() => {
    if (!isAdmin) return;
    let cancelled = false;
    api.adminGetUsers(page, 15, search).then((res) => {
      if (cancelled) return;
      setError(res.success && res.data ? null : res.status ?? 0);
      if (res.success && res.data) {
        setUsers(res.data.users);
        setTotalPages(res.data.total_pages);
      }
      setLoading(false);
    });
    return () => { cancelled = true; };
  }, [isAdmin, page, search, revision]);

  const handleBan = useCallback(async (id: string) => {
    const reason = prompt('请输入封禁原因:');
    if (!reason) return;
    const res = await api.adminBanUser(id, reason);
    if (res.success) {
      fetchUsers();
    } else {
      alert('操作失败: ' + res.error);
    }
  }, [fetchUsers]);

  const handleUnban = useCallback(async (id: string) => {
    if (!confirm('确定解除封禁？')) return;
    const res = await api.adminUnbanUser(id);
    if (res.success) {
      fetchUsers();
    } else {
      alert('操作失败: ' + res.error);
    }
  }, [fetchUsers]);

  const handleDelete = useCallback(async (id: string) => {
    if (!confirm('⚠️ 确定删除此用户？此操作不可恢复！')) return;
    const res = await api.adminDeleteUser(id);
    if (res.success) {
      fetchUsers();
    } else {
      alert('操作失败: ' + res.error);
    }
  }, [fetchUsers]);

  const handleRoleChange = useCallback(async (id: string, role: 'user' | 'admin') => {
    if (!confirm(`确定${role === 'admin' ? '设为' : '取消'}管理员？`)) return;
    const res = await api.adminUpdateUser(id, { role });
    if (res.success) {
      fetchUsers();
    } else {
      alert('操作失败: ' + res.error);
    }
  }, [fetchUsers]);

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
      <div className="flex items-center gap-3 mb-4">
        <Link href="/admin" className="p-2 rounded-lg hover:bg-white/5 text-[var(--text-muted)]">
          ←
        </Link>
        <h1 className="text-lg font-bold bg-gradient-to-r from-purple-400 to-cyan-400 bg-clip-text text-transparent">
          👥 用户管理
        </h1>
      </div>

      {/* Search */}
      <div className="mb-4">
        <input
          type="text"
          value={search}
          onChange={(e) => { setSearch(e.target.value); setPage(1); }}
          placeholder="搜索用户名或邮箱..."
          className="w-full py-2 px-4 input-cute text-sm"
        />
      </div>

      {/* Users List */}
      {loading ? (
        <div className="flex items-center justify-center py-12">
          <div className="loader-cute w-6 h-6" />
        </div>
      ) : users.length === 0 ? (
        <div className="text-center py-12">
          <p className="text-4xl mb-2">🔍</p>
          <p className="text-[var(--text-muted)]">未找到用户</p>
        </div>
      ) : (
        <div className="space-y-2">
          {users.map(u => (
            <UserRow
              key={u.id}
              user={u}
              onBan={handleBan}
              onUnban={handleUnban}
              onDelete={handleDelete}
              onRoleChange={handleRoleChange}
            />
          ))}
        </div>
      )}

      {/* Pagination */}
      {totalPages > 1 && (
        <div className="flex items-center justify-center gap-2 mt-4">
          <button
            onClick={() => setPage(p => Math.max(1, p - 1))}
            disabled={page === 1}
            className="px-3 py-1.5 rounded-lg bg-[var(--input-bg)] text-sm disabled:opacity-50"
          >
            ← 上一页
          </button>
          <span className="text-sm text-[var(--text-muted)]">
            {page} / {totalPages}
          </span>
          <button
            onClick={() => setPage(p => Math.min(totalPages, p + 1))}
            disabled={page === totalPages}
            className="px-3 py-1.5 rounded-lg bg-[var(--input-bg)] text-sm disabled:opacity-50"
          >
            下一页 →
          </button>
        </div>
      )}
    </div>
  );
}
