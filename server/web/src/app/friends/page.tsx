'use client';

import { useEffect, useState, useCallback, memo } from 'react';
import { useAuth } from '@/contexts/AuthContext';
import { useRouter } from 'next/navigation';
import { api, Friendship } from '@/lib/api';

const UCard = memo(function UCard({ name, onA, onR }: { name: string; onA?: () => void; onR: () => void }) {
  return (
    <div className="card-cute p-3 flex items-center justify-between">
      <div className="flex items-center min-w-0 gap-3">
        <div className="w-9 h-9 shrink-0 rounded-full bg-purple-500/20 flex items-center justify-center">👤</div>
        <p className="font-medium truncate" title={name}>{name}</p>
      </div>
      <div className="flex shrink-0 gap-2">
        {onA && <button onClick={onA} className="px-3 py-1.5 rounded-lg bg-gradient-to-r from-purple-500 to-cyan-500 text-sm">✅ 接受</button>}
        <button onClick={onR} className="px-2 py-1.5 rounded-lg bg-gray-700/60 hover:bg-red-500/60 text-sm">{onA ? '拒绝' : '删除'}</button>
      </div>
    </div>
  );
});

export default function FriendsPage() {
  const { user, isLoading } = useAuth();
  const router = useRouter();
  const [friends, setFriends] = useState<Friendship[]>([]);
  const [reqs, setReqs] = useState<Friendship[]>([]);
  const [loading, setLoading] = useState(true);
  const [show, setShow] = useState(false);
  const [search, setSearch] = useState('');

  const [error, setError] = useState(false);
  const [revision, setRevision] = useState(0);
  const reload = useCallback(() => {
    setLoading(true);
    setRevision(value => value + 1);
  }, []);

  const send = useCallback(async () => {
    if (!search.trim()) return;
    const r = await api.sendFriendRequest(search.trim());
    if (r.success) { alert('✨ 已发送'); setSearch(''); setShow(false); }
    else alert('失败: ' + r.error);
  }, [search]);

  const accept = useCallback(async (requestId: string) => {
    const result = await api.acceptFriendRequest(requestId);
    if (result.success) reload();
    else alert(result.error || '接受失败');
  }, [reload]);
  const remove = useCallback(async (userId: string) => {
    if (!confirm('确定移除这条记录？')) return;
    const result = await api.deleteFriend(userId);
    if (result.success) reload();
    else alert(result.error || '移除失败');
  }, [reload]);

  useEffect(() => { if (!isLoading && !user) router.push('/'); }, [user, isLoading, router]);
  useEffect(() => {
    if (!user) return;
    let cancelled = false;
    Promise.all([api.getFriends(), api.getFriendRequests()]).then(([f, r]) => {
      if (cancelled) return;
      setError(!f.success || !r.success);
      if (f.success) setFriends(f.data ?? []);
      if (r.success) setReqs(r.data ?? []);
      setLoading(false);
    });
    return () => { cancelled = true; };
  }, [user, revision]);

  if (isLoading || !user) return <div className="h-screen flex items-center justify-center"><div className="loader-cute w-6 h-6" /></div>;

  return (
    <div className="p-4">
      <div className="flex items-center justify-between mb-4">
        <h1 className="text-lg font-bold bg-gradient-to-r from-pink-400 to-rose-400 bg-clip-text text-transparent">👥 好友 <span className="text-gray-400 text-sm">({friends.length})</span></h1>
        <button onClick={() => setShow(true)} className="px-3 py-1.5 btn-glow text-sm">✨ 添加</button>
      </div>
      {loading ? <div className="flex items-center justify-center py-12"><div className="loader-cute w-6 h-6" /></div> : error ? (
        <p role="alert">无法加载好友列表 <button className="btn-glow px-3 py-1" onClick={reload}>重试</button></p>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          <div>
            <h2 className="text-sm font-bold mb-2 text-gray-300">📨 好友请求 {reqs.length > 0 && <span className="text-pink-400">({reqs.length})</span>}</h2>
            {reqs.length === 0 ? <div className="card-cute p-4 text-center"><p className="text-gray-500">暂无请求</p></div> : (
              <div className="space-y-2">{reqs.map(r => <UCard key={r.id} name={r.user_id} onA={() => accept(r.id)} onR={() => remove(r.user_id)} />)}</div>
            )}
          </div>
          <div>
            <h2 className="text-sm font-bold mb-2 text-gray-300">💕 好友列表</h2>
            {friends.length === 0 ? <div className="card-cute p-4 text-center"><p className="text-gray-500">还没有好友</p></div> : (
              <div className="space-y-2">{friends.map(f => <UCard key={f.id} name={f.friend_id} onR={() => remove(f.friend_id)} />)}</div>
            )}
          </div>
        </div>
      )}
      {show && (
        <div className="fixed inset-0 bg-black/60 flex items-center justify-center z-50 p-4">
          <div className="card-cute p-4 w-full max-w-xs">
            <h2 className="text-base font-bold mb-3">💕 添加好友</h2>
            <div className="mb-3">
              <label className="block text-sm text-gray-400 mb-1">👤 用户名</label>
              <input value={search} onChange={e => setSearch(e.target.value)} placeholder="输入用户名" className="w-full py-1.5 input-cute text-sm" />
            </div>
            <div className="flex gap-2">
              <button onClick={() => setShow(false)} className="flex-1 py-1.5 rounded-lg bg-gray-700/80 text-sm">取消</button>
              <button onClick={send} className="flex-1 py-1.5 btn-glow text-sm">发送请求</button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
