'use client';

import { useEffect, useState, useRef } from 'react';
import Link from 'next/link';
import { useAuth } from '@/contexts/AuthContext';
import { useRouter } from 'next/navigation';
import { PetAvatar } from '@/components/PetAvatar';
import { api, Pet } from '@/lib/api';

const PET_STATS = [
  { label: '饱食度', color: 'from-green-400 to-emerald-500', emoji: '🍖', key: 'hunger' },
  { label: '快乐值', color: 'from-yellow-400 to-orange-500', emoji: '😊', key: 'happiness' },
  { label: '能量值', color: 'from-blue-400 to-cyan-500', emoji: '⚡', key: 'energy' },
  { label: '亲密度', color: 'from-pink-400 to-rose-500', emoji: '💕', key: 'loyalty' },
] as const;

function AdoptPet({ onAdopt, onConflict }: { onAdopt: (pet: Pet) => void; onConflict: () => void }) {
  const [name, setName] = useState('');
  const [species, setSpecies] = useState('fox');
  const [pending, setPending] = useState(false);
  const [error, setError] = useState('');

  async function adopt(event: React.FormEvent) {
    event.preventDefault();
    if (!name.trim() || pending) return;
    setPending(true);
    setError('');
    const result = await api.createPet(name.trim(), species);
    if (result.success && result.data?.id) onAdopt(result.data);
    else if (result.status === 409) onConflict();
    else setError(result.error || '领养失败，请重试');
    setPending(false);
  }

  return (
    <form onSubmit={adopt} className="space-y-3 text-sm">
      <label className="block">
        宠物名字
        <input className="input-cute w-full mt-1" required maxLength={50} value={name}
          onChange={event => setName(event.target.value)} placeholder="给它起个名字" />
      </label>
      <label className="block">
        种类
        <select className="input-cute w-full mt-1" value={species} onChange={event => setSpecies(event.target.value)}>
          <option value="fox">🦊 狐狸</option>
          <option value="cat">🐱 小猫</option>
          <option value="dog">🐶 小狗</option>
          <option value="rabbit">🐰 兔子</option>
        </select>
      </label>
      {error && <p role="alert" className="text-red-400">{error}</p>}
      <button type="submit" disabled={pending || !name.trim()} className="w-full px-3 py-1.5 btn-glow disabled:opacity-50">
        {pending ? '领养中…' : '领养一只'}
      </button>
    </form>
  );
}

export default function DashboardPage() {
  const { user, logout, isLoading } = useAuth();
  const router = useRouter();
  const [pet, setPet] = useState<Pet | null>(null);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState(false);
  const [reload, setReload] = useState(0);
  const [uploading, setUploading] = useState(false);
  const fileInputRef = useRef<HTMLInputElement>(null);

  useEffect(() => { if (!isLoading && !user) router.replace('/'); }, [user, isLoading, router]);
  useEffect(() => {
    if (!user) return;
    const controller = new AbortController();
    api.getPet(controller.signal).then(result => {
      if (controller.signal.aborted) return;
      if (result.success && result.data?.id) setPet(result.data);
      else if (result.status !== 404) setLoadError(true);
      setLoading(false);
    });
    return () => controller.abort();
  }, [user, reload]);

  function reloadPet() {
    setLoading(true);
    setLoadError(false);
    setReload(value => value + 1);
  }

  const stats = pet?.stats ? PET_STATS.map(s => ({ ...s, v: pet.stats[s.key] })) : [];

  const handleImageUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;

    setUploading(true);
    try {
      const result = await api.uploadPetImage(file);
      if (result.success && result.data?.pet) {
        setPet(result.data.pet);
      } else {
        alert(result.error || '上传失败');
      }
    } catch {
      alert('上传失败');
    } finally {
      setUploading(false);
      if (fileInputRef.current) fileInputRef.current.value = '';
    }
  };

  if (isLoading || !user) return <div className="h-screen flex items-center justify-center"><div className="loader-cute w-6 h-6" /></div>;

  return (
    <div className="p-4">
      <div className="flex items-center justify-between mb-4">
        <div>
          <h1 className="text-lg font-bold bg-gradient-to-r from-purple-400 to-cyan-400 bg-clip-text text-transparent">欢迎回来</h1>
          <p className="text-sm text-gray-400">{user.username} ✨</p>
        </div>
        <button onClick={logout} className="px-3 py-1.5 rounded-lg bg-gray-800/60 text-sm hover:bg-gray-700/60">退出</button>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        {/* Pet */}
        <div className="card-cute p-4">
          <h2 className="text-sm font-bold mb-3 text-gray-300">🐾 我的宠物</h2>
          {loading ? (
            <div className="animate-pulse space-y-2">
              <div className="h-3 bg-gray-700/50 rounded w-2/3" />
            </div>
          ) : loadError ? (
            <div role="alert" className="text-sm space-y-2">
              <p>无法加载宠物信息</p>
              <button onClick={reloadPet} className="px-3 py-1.5 btn-glow">重试</button>
            </div>
          ) : pet ? (
            <div className="space-y-3">
              <div className="flex items-center gap-3">
                <div className="relative group">
                  <div className="w-12 h-12 rounded-xl bg-purple-500/20 flex items-center justify-center text-2xl animate-float overflow-hidden">
                    <PetAvatar pet={pet} size={48} />
                  </div>
                  <button
                    onClick={() => fileInputRef.current?.click()}
                    disabled={uploading}
                    className="absolute -bottom-1 -right-1 w-5 h-5 rounded-full bg-purple-500 text-white text-xs flex items-center justify-center opacity-0 group-hover:opacity-100 transition-opacity hover:bg-purple-400"
                    title="上传形象"
                  >
                    {uploading ? '...' : '+'}
                  </button>
                  <input
                    ref={fileInputRef}
                    type="file"
                    accept="image/png,image/jpeg,image/gif,image/webp"
                    onChange={handleImageUpload}
                    className="hidden"
                  />
                </div>
                <div>
                  <p className="font-bold break-all">{pet.name}</p>
                  <p className="text-sm text-gray-400">Lv.{pet.level} {pet.species}</p>
                </div>
              </div>
              <div className="space-y-2">
                {stats.map(s => (
                  <div key={s.key}>
                    <div className="flex justify-between text-sm mb-1">
                      <span className="text-gray-400">{s.emoji} {s.label}</span>
                      <span>{s.v ?? '—'}</span>
                    </div>
                    <div className="h-2 bg-gray-700 rounded overflow-hidden">
                      <div className={`h-full bg-gradient-to-r ${s.color} rounded`} style={{ width: `${Math.min(100, Math.max(0, s.v ?? 0))}%` }} />
                    </div>
                  </div>
                ))}
              </div>
            </div>
          ) : (
            <AdoptPet onAdopt={setPet} onConflict={reloadPet} />
          )}
        </div>

        {/* Quick */}
        <div className="card-cute p-4">
          <h2 className="text-sm font-bold mb-3 text-gray-300">⚡ 快捷入口</h2>
          <div className="grid grid-cols-2 gap-2">
            {[
              { href: '/plaza', icon: '🌟', label: '广场' },
              { href: '/rooms', icon: '💬', label: '房间' },
              { href: '/friends', icon: '👥', label: '好友' },
              { href: '/llm', icon: '🤖', label: 'AI聊天' },
            ].map(i => (
              <Link key={i.href} href={i.href} className="p-3 rounded-xl bg-gray-800/40 hover:bg-gray-700/40 text-center transition-all hover:scale-[1.02]">
                <span className="text-xl block mb-1">{i.icon}</span>
                <span className="text-sm text-gray-300">{i.label}</span>
              </Link>
            ))}
          </div>
        </div>

        {/* Stats */}
        <div className="card-cute p-4">
          <h2 className="text-sm font-bold mb-3 text-gray-300">📊 数据概览</h2>
          <div className="space-y-2">
            {[
              { e: '🏅', l: '宠物等级', v: pet?.level, c: 'text-green-400' },
              { e: '🌟', l: '经验值', v: pet?.experience, c: 'text-purple-400' },
              { e: '📖', l: '记忆条数', v: pet ? pet.memory?.length ?? 0 : null, c: 'text-yellow-400' },
            ].map(i => (
              <div key={i.l} className="flex items-center justify-between p-2.5 rounded-lg bg-gray-800/30">
                <span className="text-sm text-gray-400">{i.e} {i.l}</span>
                <span className={`font-bold ${i.c}`}>{i.v ?? '—'}</span>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
}
