'use client';

import { useEffect, useState, useCallback, useRef, memo } from 'react';
import { useAuth } from '@/contexts/AuthContext';
import { useRouter } from 'next/navigation';
import { api } from '@/lib/api';

interface M { role: 'user' | 'assistant' | 'system'; content: string }

const Msg = memo(function Msg({ m, p }: { m: M; p: string }) {
  const u = m.role === 'user', s = m.role === 'system';
  return (
    <div className={`flex ${u ? 'justify-end' : 'justify-start'}`}>
      <div className={`max-w-[80%] px-3 py-2 text-sm ${u ? 'bubble-sent' : s ? 'rounded-xl bg-red-900/30 text-red-300' : 'bubble-received'}`}>
        {!u && <p className="text-xs text-purple-400 mb-1 font-medium">{s ? '⚠️ 系统' : `🤖 ${p}`}</p>}
        <p className="whitespace-pre-wrap leading-relaxed">{m.content}</p>
      </div>
    </div>
  );
});

export default function LLMPage() {
  const { user, isLoading } = useAuth();
  const router = useRouter();
  const [msgs, setMsgs] = useState<M[]>([]);
  const [input, setInput] = useState('');
  const [loading, setLoading] = useState(false);
  const [pros, setPros] = useState<string[]>([]);
  const [pro, setPro] = useState('');
  const [model, setModel] = useState('');
  const ref = useRef<HTMLDivElement>(null);
  const pending = useRef<AbortController | null>(null);

  function clear() {
    pending.current?.abort();
    pending.current = null;
    setLoading(false);
    setMsgs([]);
  }

  const send = useCallback(async () => {
    if (!input.trim() || pending.current) return;
    if (new TextEncoder().encode(input.trim()).length > 32000) return alert('消息过长，请缩短后再发送');
    const controller = new AbortController();
    pending.current = controller;
    const nm = [...msgs, { role: 'user' as const, content: input.trim() }];
    setMsgs(nm); setInput(''); setLoading(true);
    // Local error notices are not model instructions. Keep the latest complete turns.
    const history = nm.filter(message => message.role !== 'system').slice(-49);
    const result = await api.llmChat(history, pro || undefined, model || undefined, controller.signal);
    if (controller.signal.aborted) return;
    pending.current = null;
    setLoading(false);
    if (result.success && result.data) setMsgs([...nm, { role: 'assistant', content: result.data.content }]);
    else setMsgs([...nm, { role: 'system', content: result.error || '请求失败' }]);
  }, [input, msgs, pro, model]);

  useEffect(() => { if (!isLoading && !user) router.push('/'); }, [user, isLoading, router]);
  useEffect(() => {
    if (!user) return;
    const controller = new AbortController();
    api.getLlmProviders(controller.signal).then(result => {
      if (controller.signal.aborted || !result.success) return;
      const providers = result.data?.providers ?? [];
      setPros(providers);
      setPro(providers[0] ?? '');
    });
    return () => {
      controller.abort();
      pending.current?.abort();
    };
  }, [user]);
  useEffect(() => { ref.current?.scrollIntoView({ behavior: 'smooth' }); }, [msgs]);

  if (isLoading || !user) return <div className="h-screen flex items-center justify-center"><div className="loader-cute w-6 h-6" /></div>;

  return (
    <div className="h-screen flex flex-col p-4">
      <div className="flex items-center justify-between mb-3">
        <h1 className="text-lg font-bold bg-gradient-to-r from-green-400 to-emerald-400 bg-clip-text text-transparent">🤖 AI 聊天</h1>
        <div className="flex items-center gap-2">
          <select value={pro} onChange={e => setPro(e.target.value)} className="py-1.5 input-cute text-sm">{pros.length ? pros.map(p => <option key={p} value={p}>{p}</option>) : <option value="">默认服务</option>}</select>
          <input value={model} onChange={e => setModel(e.target.value)} placeholder="版本" className="py-1.5 input-cute text-sm w-20" />
          <button onClick={clear} className="px-2 py-1.5 rounded-lg bg-gray-700/60 text-sm">🗑️ 清空</button>
        </div>
      </div>
      <div className="flex-1 overflow-y-auto space-y-2 mb-3">
        {msgs.length === 0 ? <div className="text-center text-gray-500 mt-8"><p className="text-4xl mb-2 animate-float">🤖</p><p>开始和 AI 对话吧！</p></div> : msgs.map((m, i) => <Msg key={i} m={m} p={pro} />)}
        {loading && <div className="flex justify-start"><div className="card-cute p-2 flex items-center gap-2"><div className="loader-cute w-4 h-4 border-2" /><span className="text-sm text-gray-400">AI 思考中...</span></div></div>}
        <div ref={ref} />
      </div>
      <div className="flex gap-2">
        <textarea value={input} onChange={e => setInput(e.target.value)} onKeyDown={e => e.key === 'Enter' && !e.nativeEvent.isComposing && !e.shiftKey && (e.preventDefault(), send())} placeholder="输入你的问题..." className="flex-1 py-1.5 input-cute text-sm resize-none" rows={2} disabled={loading} />
        <button onClick={send} disabled={loading || !input.trim()} className="px-3 btn-glow text-sm disabled:opacity-50">发送 🚀</button>
      </div>
    </div>
  );
}
