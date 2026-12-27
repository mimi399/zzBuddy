import Link from 'next/link';

export function AdminError({ status }: { status: number }) {
  return (
    <div role="alert" className="card-cute p-5 m-4 space-y-3 text-sm">
      <p>{status === 404 ? '当前服务未提供此管理接口。' : '管理数据加载失败，请稍后重试。'}</p>
      <div className="flex items-center gap-4">
        <button className="btn-glow px-3 py-1.5" onClick={() => window.location.reload()}>重试</button>
        <Link href="/dashboard">返回主页</Link>
      </div>
    </div>
  );
}
