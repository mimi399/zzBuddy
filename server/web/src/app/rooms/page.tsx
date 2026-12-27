'use client';

import { useEffect, useState, useCallback, memo } from 'react';
import { useAuth } from '@/contexts/AuthContext';
import { useRouter } from 'next/navigation';
import { api, Room } from '@/lib/api';

const DEF = { name: '', description: '', password: '', max_members: 20, is_public: true };

const RCard = memo(function RCard({ r, onJoin }: { r: Room; onJoin: (room: Room) => void }) {
  return (
    <div className="card-cute p-3 hover:scale-[1.01] transition-transform">
      <div className="flex items-start justify-between mb-2">
        <div className="flex-1 min-w-0">
          <h3 className="font-bold truncate">{r.name}</h3>
          <p className="text-sm text-gray-400 truncate">{r.description || '暂无描述'}</p>
        </div>
        <span className="text-sm ml-2">{r.has_password ? '🔒' : '🌐'}</span>
      </div>
      <div className="flex items-center justify-between text-sm text-gray-500 mb-2">
        <span>👥 {r.member_count ?? '—'}/{r.max_members}</span>
      </div>
      <button onClick={() => onJoin(r)} className="w-full py-1.5 btn-glow text-sm font-bold">🚀 加入</button>
    </div>
  );
});

export default function RoomsPage() {
  const { user, isLoading } = useAuth();
  const router = useRouter();
  const [rooms, setRooms] = useState<Room[]>([]);
  const [loading, setLoading] = useState(true);
  const [show, setShow] = useState(false);
  const [form, setForm] = useState(DEF);
  const [pending, setPending] = useState(false);
  const [joinId, setJoinId] = useState<string | null>(null);
  const [error, setError] = useState(false);
  const [revision, setRevision] = useState(0);

  const reload = useCallback(() => {
    setLoading(true);
    setRevision(value => value + 1);
  }, []);

  async function create(event: React.FormEvent) {
    event.preventDefault();
    if (pending || !form.name.trim()) return;
    if (!form.is_public && !form.password.trim()) return alert('私有房间需要密码');
    if (new TextEncoder().encode(form.password).length > 72) return alert('密码不能超过 72 字节');
    setPending(true);
    const result = await api.createRoom({ ...form, name: form.name.trim() });
    setPending(false);
    if (result.success && result.data) {
      if (!form.is_public) alert(`已创建私有房间。请保存房间 ID，邀请好友时需要用到。\n${result.data.id}`);
      setShow(false);
      setForm(DEF);
      reload();
    } else alert(result.error || '创建失败');
  }

  const join = useCallback(async (id: string, password?: string) => {
    if (!id || pending) return;
    if (password && new TextEncoder().encode(password).length > 72) return alert('密码不能超过 72 字节');
    if (!/^[a-f\d]{8}-(?:[a-f\d]{4}-){3}[a-f\d]{12}$/i.test(id)) return alert('房间 ID 格式不正确');
    setPending(true);
    const result = await api.joinRoom(id, password);
    setPending(false);
    if (result.success) {
      setJoinId(null);
      reload();
      alert('🎉 成功加入！');
    } else alert(result.error || '加入失败');
  }, [pending, reload]);

  const chooseRoom = useCallback((room: Room) => {
    if (room.has_password) setJoinId(room.id);
    else void join(room.id);
  }, [join]);

  useEffect(() => { if (!isLoading && !user) router.push('/'); }, [user, isLoading, router]);
  useEffect(() => {
    if (!user) return;
    let cancelled = false;
    api.getRooms().then((r) => {
      if (cancelled) return;
      setError(!r.success);
      if (r.success) setRooms(r.data ?? []);
      setLoading(false);
    });
    return () => { cancelled = true; };
  }, [user, revision]);

  if (isLoading || !user) return <div className="h-screen flex items-center justify-center"><div className="loader-cute w-6 h-6" /></div>;

  return (
    <div className="p-4">
      <div className="flex items-center justify-between mb-4">
        <h1 className="text-lg font-bold bg-gradient-to-r from-cyan-400 to-blue-400 bg-clip-text text-transparent">💬 聊天房间</h1>
        <div className="flex gap-2">
          <button onClick={() => setJoinId('')} className="px-3 py-1.5 rounded-lg bg-gray-700/60 text-sm">按 ID 加入</button>
          <button onClick={() => setShow(true)} className="px-3 py-1.5 btn-glow text-sm">✨ 创建</button>
        </div>
      </div>
      {loading ? <div className="flex items-center justify-center py-12"><div className="loader-cute w-6 h-6" /></div> : error ? (
        <p role="alert">无法加载房间列表 <button className="btn-glow px-3 py-1" onClick={reload}>重试</button></p>
      ) : rooms.length === 0 ? (
        <div className="text-center py-12"><p className="text-4xl mb-3 animate-bounce">🏠</p><p className="text-gray-400">还没有房间</p></div>
      ) : (
        <div className="grid grid-cols-2 md:grid-cols-3 lg:grid-cols-4 gap-3">
          {rooms.map(r => <RCard key={r.id} r={r} onJoin={chooseRoom} />)}
        </div>
      )}
      {joinId !== null && (
        <div className="fixed inset-0 bg-black/60 flex items-center justify-center z-50 p-4">
          <form className="card-cute p-4 w-full max-w-sm space-y-3" onSubmit={event => {
            event.preventDefault();
            const fields = new FormData(event.currentTarget);
            void join(String(fields.get('id')).trim(), String(fields.get('password')));
          }}>
            <h2 className="text-base font-bold">加入房间</h2>
            <input name="id" aria-label="房间 ID" required defaultValue={joinId} readOnly={!!joinId} placeholder="房间 ID" className="input-cute w-full text-sm" />
            <input name="password" aria-label="房间密码" type="password" placeholder="房间密码（如有）" className="input-cute w-full text-sm" />
            <div className="flex gap-2">
              <button type="button" disabled={pending} onClick={() => setJoinId(null)} className="flex-1 py-1.5 rounded-lg bg-gray-700/80 text-sm">取消</button>
              <button disabled={pending} className="flex-1 py-1.5 btn-glow text-sm">加入</button>
            </div>
          </form>
        </div>
      )}
      {show && (
        <div className="fixed inset-0 bg-black/60 flex items-center justify-center z-50 p-4">
          <form onSubmit={create} className="card-cute p-4 w-full max-w-sm">
            <h2 className="text-base font-bold mb-3">🏠 创建房间</h2>
            <div className="space-y-3">
              <div>
                <label className="block text-sm text-gray-400 mb-1">📝 名称</label>
                <input value={form.name} required maxLength={100} onChange={e => setForm({ ...form, name: e.target.value })} placeholder="房间名称" className="w-full py-1.5 input-cute text-sm" />
              </div>
              <div>
                <label className="block text-sm text-gray-400 mb-1">📄 描述</label>
                <textarea value={form.description} onChange={e => setForm({ ...form, description: e.target.value })} placeholder="简单介绍" className="w-full py-1.5 input-cute text-sm resize-none" rows={2} />
              </div>
              <div className="grid grid-cols-2 gap-2">
                <div>
                  <label className="block text-sm text-gray-400 mb-1">🔐 密码</label>
                  <input type="password" required={!form.is_public} value={form.password} onChange={e => setForm({ ...form, password: e.target.value })} placeholder={form.is_public ? '可选' : '私有房间必填'} className="w-full py-1.5 input-cute text-sm" />
                </div>
                <div>
                  <label className="block text-sm text-gray-400 mb-1">👥 人数</label>
                  <input type="number" value={form.max_members} onChange={e => setForm({ ...form, max_members: +e.target.value || 20 })} className="w-full py-1.5 input-cute text-sm" min={2} max={500} />
                </div>
              </div>
              <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={form.is_public} onChange={e => setForm({ ...form, is_public: e.target.checked })} className="w-4 h-4" />公开房间</label>
            </div>
            <div className="flex gap-2 mt-4">
              <button type="button" disabled={pending} onClick={() => { setShow(false); setForm(DEF); }} className="flex-1 py-1.5 rounded-lg bg-gray-700/80 text-sm">取消</button>
              <button disabled={pending || !form.name.trim()} className="flex-1 py-1.5 btn-glow text-sm">创建</button>
            </div>
          </form>
        </div>
      )}
    </div>
  );
}
