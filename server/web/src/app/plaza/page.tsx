'use client';

import { useEffect, useState, useRef, useCallback, memo } from 'react';
import { useAuth } from '@/contexts/AuthContext';
import { useRouter } from 'next/navigation';
import { wsClient } from '@/lib/websocket';
import { api, PetPublic } from '@/lib/api';
import { PetAvatar } from '@/components/PetAvatar';

interface Msg { id: string; uid: string; content: string; type: 'chat' | 'sys' }

const MsgItem = memo(function MsgItem({ m, me }: { m: Msg; me: string }) {
  if (m.type === 'sys') return <div className="text-center"><span className="px-3 py-1 rounded-full bg-gray-800/60 text-gray-400 text-xs">{m.content}</span></div>;
  const own = m.uid === me;
  return (
    <div className={`flex ${own ? 'justify-end' : 'justify-start'}`}>
      <div className={`max-w-[70%] px-3 py-2 text-sm ${own ? 'bubble-sent' : 'bubble-received'}`}>
        {!own && <span className="text-purple-400 text-xs font-medium block mb-0.5">{m.uid}</span>}
        <p className="break-words">{m.content}</p>
      </div>
    </div>
  );
});

export default function PlazaPage() {
  const { user, isLoading } = useAuth();
  const router = useRouter();
  const [msgs, setMsgs] = useState<Msg[]>([]);
  const [input, setInput] = useState('');
  const [conn, setConn] = useState(false);
  const [pets, setPets] = useState<PetPublic[]>([]);
  const ref = useRef<HTMLDivElement>(null);
  const msgSeq = useRef(0);

  const add = useCallback((content: string, type: 'chat' | 'sys', uid?: string) => {
    const id = String(++msgSeq.current);
    setMsgs(p => [...p.slice(-199), { id, content, type, uid: uid || 'sys' }]);
  }, []);

  useEffect(() => { if (!isLoading && !user) router.push('/'); }, [user, isLoading, router]);

  useEffect(() => {
    if (!user) return;
    const userId = user.id;
    let cancelled = false;
    let joined = false;
    let refreshTimer: ReturnType<typeof setTimeout> | undefined;
    let request: AbortController | undefined;

    const refreshPets = () => {
      if (!joined || refreshTimer !== undefined) return;
      refreshTimer = setTimeout(() => {
        refreshTimer = undefined;
        request?.abort();
        const controller = new AbortController();
        request = controller;
        api.getPlazaPets(controller.signal).then(result => {
          if (controller.signal.aborted) return;
          if (result.success) setPets(result.data ?? []);
          else add('暂时无法加载在线宠物', 'sys');
        });
      }, 500);
    };

    const stopRefresh = () => {
      clearTimeout(refreshTimer);
      refreshTimer = undefined;
      request?.abort();
    };

    // Handlers must be registered BEFORE connect(): the "connected" event fires
    // synchronously when the socket opens.
    const onConnected = () => {
      wsClient.joinPlaza({ pet_id: 'pet_' + userId, pet_name: user.username, position_x: 50, position_y: 50 });
    };
    const onJoin = (_type: string, payload: Record<string, unknown>) => {
      if (payload.user_id === userId && !joined) {
        joined = true;
        setConn(true);
        add('✨ 已加入广场', 'sys');
      }
      refreshPets();
    };
    const onChat = (_type: string, p: Record<string, unknown>) => {
      add(String(p.content ?? ''), 'chat', typeof p.user_id === 'string' ? p.user_id : undefined);
    };
    const onDisconnected = () => {
      if (joined) add('💔 断开连接', 'sys');
      joined = false;
      stopRefresh();
      setPets([]);
      setConn(false);
    };
    const onError = (_type: string, payload: Record<string, unknown>) => {
      add(String(payload.error ?? '请求失败'), 'sys');
    };

    wsClient.on('connected', onConnected);
    wsClient.on('plaza:join', onJoin);
    wsClient.on('plaza:leave', refreshPets);
    wsClient.on('error', onError);
    wsClient.on('plaza:chat', onChat);
    wsClient.on('disconnected', onDisconnected);

    wsClient.connect().catch(() => {
      if (cancelled) return;
      setConn(false);
      add('⚠️ 连接失败', 'sys');
    });

    return () => {
      cancelled = true;
      stopRefresh();
      wsClient.off('connected', onConnected);
      wsClient.off('plaza:join', onJoin);
      wsClient.off('plaza:leave', refreshPets);
      wsClient.off('error', onError);
      wsClient.off('plaza:chat', onChat);
      wsClient.off('disconnected', onDisconnected);
      if (joined) wsClient.leavePlaza();
      wsClient.disconnect();
    };
  }, [user, add]);

  const send = useCallback(() => {
    if (!input.trim() || !conn) return;
    // The server broadcasts to the sender too.
    if (wsClient.sendPlazaChat(input.trim())) setInput('');
    else add('发送失败，请稍后重试', 'sys');
  }, [input, conn, add]);

  useEffect(() => { ref.current?.scrollIntoView({ behavior: 'smooth' }); }, [msgs]);

  if (isLoading || !user) return <div className="h-screen flex items-center justify-center"><div className="loader-cute w-6 h-6" /></div>;

  return (
    <div className="h-screen flex">
      <div className="flex-1 flex flex-col p-4">
        <div className="flex items-center justify-between mb-3">
          <h1 className="text-lg font-bold bg-gradient-to-r from-yellow-400 to-orange-400 bg-clip-text text-transparent">🌟 中央广场</h1>
          <span className={`text-sm ${conn ? 'text-green-400' : 'text-red-400'}`}>{conn ? '🟢 已连接' : '🔴 离线'}</span>
        </div>
        <div className="flex-1 overflow-y-auto space-y-2 mb-3">
          {msgs.length === 0 ? <div className="text-center text-gray-500 mt-8"><p className="text-3xl mb-2 animate-bounce">🌟</p><p>欢迎来到广场！</p></div> : msgs.map(m => <MsgItem key={m.id} m={m} me={user?.id || ''} />)}
          <div ref={ref} />
        </div>
        <div className="flex gap-2">
          <input value={input} maxLength={1000} onChange={e => setInput(e.target.value)} onKeyDown={e => e.key === 'Enter' && !e.nativeEvent.isComposing && send()} placeholder="说点什么..." className="flex-1 py-1.5 input-cute text-sm" disabled={!conn} />
          <button onClick={send} disabled={!conn || !input.trim()} className="px-3 btn-glow text-sm disabled:opacity-50">发送</button>
        </div>
      </div>
      <div className="w-44 border-l border-purple-500/10 p-3 hidden md:block">
        <h3 className="text-sm font-bold mb-2 text-gray-300">🐾 在线宠物 <span className="text-purple-400">{pets.length}</span></h3>
        <div className="space-y-1.5 mb-4 max-h-40 overflow-y-auto">
          {pets.length === 0 ? <p className="text-sm text-gray-500 text-center py-2">暂无</p> : pets.map(p => (
            <div key={p.id} className="flex items-center gap-2 p-2 rounded-lg bg-gray-800/30">
              <div className="w-8 h-8 rounded-full overflow-hidden flex items-center justify-center text-lg">
                <PetAvatar pet={p} size={32} />
              </div>
              <div className="flex-1 min-w-0">
                <p className="text-sm truncate">{p.name}</p>
                <p className="text-xs text-gray-500">Lv.{p.level}</p>
              </div>
            </div>
          ))}
        </div>
        <div className="space-y-1">
          {['👋 招手', '💃 跳舞', '🦘 蹦跳'].map((a, i) => (
            <button key={i} disabled={!conn} onClick={() => wsClient.sendPetAction(['wave', 'dance', 'jump'][i])} className="w-full py-1.5 rounded-lg bg-gray-800/40 hover:bg-gray-700/40 text-sm disabled:opacity-50">{a}</button>
          ))}
        </div>
      </div>
    </div>
  );
}
