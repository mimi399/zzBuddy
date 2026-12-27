'use client';

import { useEffect, useState, useCallback, memo } from 'react';
import { useAuth } from '@/contexts/AuthContext';
import { AdminError } from '@/components/AdminError';
import { useRouter } from 'next/navigation';
import { api, AdminRoom } from '@/lib/api';
import Link from 'next/link';

const RoomRow = memo(function RoomRow({
  room,
  onDelete,
}: {
  room: AdminRoom;
  onDelete: (id: string) => void;
}) {
  const [showActions, setShowActions] = useState(false);

  return (
    <div className="flex items-center justify-between p-3 rounded-lg bg-[var(--input-bg)] hover:bg-[var(--card-bg-alt)] transition-colors">
      <div className="flex items-center gap-3 flex-1 min-w-0">
        <div className={`w-10 h-10 rounded-lg flex items-center justify-center flex-shrink-0 ${
          room.is_public ? 'bg-gradient-to-br from-cyan-500 to-blue-500' : 'bg-gradient-to-br from-gray-500 to-gray-600'
        }`}>
          {room.is_public ? '🌐' : '🔒'}
        </div>
        <div className="flex-1 min-w-0">
          <div className="flex items-center gap-2">
            <p className="font-medium truncate">{room.name}</p>
            <span className="text-xs px-2 py-0.5 rounded-full bg-purple-500/20 text-purple-400 flex-shrink-0">
              {room.member_count}/{room.max_members}
            </span>
          </div>
          <p className="text-xs text-[var(--text-muted)] truncate">{room.description || '无描述'}</p>
          <div className="flex items-center gap-3 mt-0.5 text-xs text-[var(--text-muted)]">
            <span>房主: {room.owner_name}</span>
            {room.last_activity && <span>活动: {new Date(room.last_activity).toLocaleDateString()}</span>}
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
            <div className="absolute right-0 top-full mt-1 w-32 bg-[var(--card-bg)] border border-[var(--border-color)] rounded-lg shadow-lg z-50 overflow-hidden">
              <button
                onClick={() => { onDelete(room.id); setShowActions(false); }}
                className="w-full px-3 py-2 text-left text-sm hover:bg-white/5 flex items-center gap-2 text-red-400"
              >
                🗑️ 删除房间
              </button>
            </div>
          </>
        )}
      </div>
    </div>
  );
});

export default function AdminRoomsPage() {
  const { user, isLoading, isAdmin } = useAuth();
  const router = useRouter();
  const [rooms, setRooms] = useState<AdminRoom[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<number | null>(null);
  const [page, setPage] = useState(1);
  const [totalPages, setTotalPages] = useState(1);

  const [revision, setRevision] = useState(0);

  useEffect(() => {
    if (!isLoading && !user) router.push('/');
    if (!isLoading && user && !isAdmin) router.push('/dashboard');
  }, [user, isLoading, isAdmin, router]);

  useEffect(() => {
    if (!isAdmin) return;
    let cancelled = false;
    api.adminGetRooms(page, 15).then((res) => {
      if (cancelled) return;
      setError(res.success && res.data ? null : res.status ?? 0);
      if (res.success && res.data) {
        setRooms(res.data.rooms);
        setTotalPages(res.data.total_pages);
      }
      setLoading(false);
    });
    return () => { cancelled = true; };
  }, [isAdmin, page, revision]);

  const handleDelete = useCallback(async (id: string) => {
    if (!confirm('⚠️ 确定删除此房间？此操作不可恢复！')) return;
    const res = await api.adminDeleteRoom(id);
    if (res.success) {
      setRevision(value => value + 1);
    } else {
      alert('操作失败: ' + res.error);
    }
  }, []);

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
        <h1 className="text-lg font-bold bg-gradient-to-r from-cyan-400 to-blue-400 bg-clip-text text-transparent">
          🏠 房间管理
        </h1>
      </div>

      {/* Stats */}
      <div className="grid grid-cols-2 gap-3 mb-4">
        <div className="card-cute p-3 text-center">
          <p className="text-xl font-bold">{rooms.length}</p>
          <p className="text-xs text-[var(--text-muted)]">当前页房间</p>
        </div>
        <div className="card-cute p-3 text-center">
          <p className="text-xl font-bold">{rooms.filter(r => r.is_public).length}</p>
          <p className="text-xs text-[var(--text-muted)]">公开房间</p>
        </div>
      </div>

      {/* Rooms List */}
      {loading ? (
        <div className="flex items-center justify-center py-12">
          <div className="loader-cute w-6 h-6" />
        </div>
      ) : rooms.length === 0 ? (
        <div className="text-center py-12">
          <p className="text-4xl mb-2">🏠</p>
          <p className="text-[var(--text-muted)]">暂无房间</p>
        </div>
      ) : (
        <div className="space-y-2">
          {rooms.map(r => (
            <RoomRow key={r.id} room={r} onDelete={handleDelete} />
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
