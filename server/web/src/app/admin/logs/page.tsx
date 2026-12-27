'use client';

import { useEffect, useState, memo } from 'react';
import { useAuth } from '@/contexts/AuthContext';
import { AdminError } from '@/components/AdminError';
import { useRouter } from 'next/navigation';
import { api, AdminLog } from '@/lib/api';
import Link from 'next/link';

const ACTION_COLORS: Record<string, string> = {
  user_ban: 'text-red-400 bg-red-500/10',
  user_unban: 'text-green-400 bg-green-500/10',
  user_delete: 'text-red-400 bg-red-500/10',
  user_role_change: 'text-yellow-400 bg-yellow-500/10',
  room_delete: 'text-red-400 bg-red-500/10',
  system_config: 'text-purple-400 bg-purple-500/10',
};

const ACTION_LABELS: Record<string, string> = {
  user_ban: '封禁用户',
  user_unban: '解除封禁',
  user_delete: '删除用户',
  user_role_change: '更改角色',
  room_delete: '删除房间',
  system_config: '系统配置',
};

const LogRow = memo(function LogRow({ log }: { log: AdminLog }) {
  const colorClass = ACTION_COLORS[log.action] || 'text-gray-400 bg-gray-500/10';
  const actionLabel = ACTION_LABELS[log.action] || log.action;

  return (
    <div className="p-3 rounded-lg bg-[var(--input-bg)]">
      <div className="flex items-start justify-between gap-2">
        <div className="flex-1 min-w-0">
          <div className="flex items-center gap-2 mb-1">
            <span className={`text-xs px-2 py-0.5 rounded-full ${colorClass}`}>
              {actionLabel}
            </span>
            <span className="text-xs text-[var(--text-muted)]">
              {log.target_type === 'user' ? '👤' : log.target_type === 'room' ? '🏠' : '⚙️'}
            </span>
          </div>
          <p className="text-sm">{log.details}</p>
          <div className="flex items-center gap-3 mt-1.5 text-xs text-[var(--text-muted)]">
            <span>操作人: {log.admin_name}</span>
            <span>•</span>
            <span>{new Date(log.created_at).toLocaleString()}</span>
          </div>
        </div>
      </div>
    </div>
  );
});

export default function AdminLogsPage() {
  const { user, isLoading, isAdmin } = useAuth();
  const router = useRouter();
  const [logs, setLogs] = useState<AdminLog[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<number | null>(null);
  const [page, setPage] = useState(1);
  const [totalPages, setTotalPages] = useState(1);

  useEffect(() => {
    if (!isLoading && !user) router.push('/');
    if (!isLoading && user && !isAdmin) router.push('/dashboard');
  }, [user, isLoading, isAdmin, router]);

  useEffect(() => {
    if (!isAdmin) return;
    let cancelled = false;
    api.adminGetLogs(page, 20).then((res) => {
      if (cancelled) return;
      setError(res.success && res.data ? null : res.status ?? 0);
      if (res.success && res.data) {
        setLogs(res.data.logs);
        setTotalPages(res.data.total_pages);
      }
      setLoading(false);
    });
    return () => { cancelled = true; };
  }, [isAdmin, page]);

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
        <h1 className="text-lg font-bold bg-gradient-to-r from-green-400 to-emerald-400 bg-clip-text text-transparent">
          📋 操作日志
        </h1>
      </div>

      {/* Filter Tags */}
      <div className="flex flex-wrap gap-2 mb-4">
        {Object.entries(ACTION_LABELS).map(([key, label]) => (
          <span key={key} className={`text-xs px-2.5 py-1 rounded-full ${ACTION_COLORS[key] || 'bg-gray-500/10 text-gray-400'}`}>
            {label}
          </span>
        ))}
      </div>

      {/* Logs List */}
      {loading ? (
        <div className="flex items-center justify-center py-12">
          <div className="loader-cute w-6 h-6" />
        </div>
      ) : logs.length === 0 ? (
        <div className="text-center py-12">
          <p className="text-4xl mb-2">📋</p>
          <p className="text-[var(--text-muted)]">暂无日志记录</p>
        </div>
      ) : (
        <div className="space-y-2">
          {logs.map(log => (
            <LogRow key={log.id} log={log} />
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
