'use client'
import { useEffect, useRef, useState } from 'react'
import { ChevronLeft, ChevronRight, X } from 'lucide-react'
import { PAPEIS_SITE } from '@/lib/site'
import { LEGAL_URL } from '@/lib/legal'

/** Carrossel das telas: arrasta, rola, usa as setas ou abre em tamanho grande. */
export function Vitrine({ telas }: { telas: [string, string, string][] }) {
  const ref = useRef<HTMLUListElement>(null), [z, setZ] = useState<number | null>(null), dlg = useRef<HTMLDialogElement>(null), arr = useRef({ x: 0, s: 0, on: false, mexeu: false })
  const ir = (d: number) => ref.current?.scrollBy({ left: d * (ref.current.firstElementChild as HTMLElement).offsetWidth, behavior: 'smooth' })
  useEffect(() => { if (z !== null && !dlg.current?.open) dlg.current?.showModal() }, [z])
  return <><div className="vit-s"><button onClick={() => ir(-1)} aria-label="Telas anteriores"><ChevronLeft size={20} /></button><button onClick={() => ir(1)} aria-label="Próximas telas"><ChevronRight size={20} /></button></div>
    <ul className="vit" ref={ref} tabIndex={0} aria-label="Telas do painel" onPointerDown={(e) => { if (e.pointerType === 'mouse') arr.current = { x: e.clientX, s: ref.current!.scrollLeft, on: true, mexeu: false } }} onPointerMove={(e) => { const a = arr.current; if (a.on) { const d = e.clientX - a.x; if (Math.abs(d) > 6) { a.mexeu = true; ref.current!.classList.add('arr') } ref.current!.scrollLeft = a.s - d } }} onPointerUp={() => { arr.current.on = false; ref.current!.classList.remove('arr') }} onPointerLeave={() => { arr.current.on = false; ref.current!.classList.remove('arr') }}>{telas.map(([id, n, t], i) => <li key={id}><button onClick={() => !arr.current.mexeu && setZ(i)} aria-label={`Ampliar a tela ${n}`}><img src={`/site/tela-${id}.webp`} alt={`Tela ${n} do painel, com dados de exemplo`} width="1280" height="800" loading="lazy" draggable={false} /><span><small>{t}</small><b>{n}</b></span></button></li>)}</ul>
    {z !== null && <dialog ref={dlg} className="amp" aria-label={telas[z][1]} onCancel={(e) => { e.preventDefault(); setZ(null) }} onPointerDown={(e) => e.target === dlg.current && setZ(null)} onKeyDown={(e) => { if (e.key === 'ArrowRight') setZ((z + 1) % telas.length); if (e.key === 'ArrowLeft') setZ((z + telas.length - 1) % telas.length) }}><img src={`/site/tela-${telas[z][0]}.webp`} alt={`Tela ${telas[z][1]}`} /><p>{telas[z][1]}<small>Dados de exemplo</small></p><button onClick={() => setZ(null)} aria-label="Fechar"><X size={20} /></button></dialog>}</>
}

/** Quem vê o quê: cada foto em volta troca o cartão do meio. */
export function Papeis() {
  const [i, setI] = useState(0), p = PAPEIS_SITE[i], n = PAPEIS_SITE.length
  return <div className="pap"><div className="pap-f">{PAPEIS_SITE.map((x, k) => <button key={x.id} aria-pressed={k === i} onClick={() => setI(k)}><img src={`/site/${x.foto}-p.webp`} alt="" width="84" height="84" loading="lazy" /><span>{x.nome}</span></button>)}</div>
    <article key={p.id} aria-live="polite"><header><h3>{p.nome}</h3><p>{p.quem}</p></header><ul>{p.ve.map((v) => <li key={v}>{v}</li>)}</ul><footer>{p.nao}</footer></article>
    <div className="vit-s"><button onClick={() => setI((i + n - 1) % n)} aria-label="Papel anterior"><ChevronLeft size={20} /></button><button onClick={() => setI((i + 1) % n)} aria-label="Próximo papel"><ChevronRight size={20} /></button></div></div>
}

/** Uma prateleira de exemplo: mexa e veja a situação e a compra mudarem. É a mesma conta do painel. */
export function Prove() {
  const [tem, setTem] = useState(4), [sai, setSai] = useState(1.5), [min, setMin] = useState(5), [dias, setDias] = useState(7), nf = (v: number) => v.toLocaleString('pt-BR', { maximumFractionDigits: 1 })
  const dura = sai ? tem / sai : null, falta = Math.max(0, Math.ceil((min + sai * dias - tem) * 10 - 1e-9) / 10), sit = tem <= 0 ? ['Acabou', 'r'] : tem <= min ? ['Repor', 'm'] : ['Em dia', 'b']
  const C = ({ n, v, m, max, p }: { n: string; v: number; m: (v: number) => void; max: number; p: number }) => <label><span>{n}<b>{nf(v)} {n.startsWith('Comprar') ? (v === 1 ? 'dia' : 'dias') : 'kg'}</b></span><input type="range" min={0} max={max} step={p} value={v} style={{ '--v': `${(v / max) * 100}%` } as React.CSSProperties} onChange={(e) => m(Number(e.target.value))} /></label>
  return <div className="prv"><div className="prv-c">{C({ n: 'Tem na câmara fria', v: tem, m: setTem, max: 20, p: 0.5 })}{C({ n: 'Sai por dia', v: sai, m: setSai, max: 6, p: 0.1 })}{C({ n: 'Mínimo que você definiu', v: min, m: setMin, max: 15, p: 0.5 })}{C({ n: 'Comprar para', v: dias, m: setDias, max: 30, p: 1 })}</div>
    <div className="prv-r" aria-live="polite"><p>Camarão limpo<span className={sit[1]}>{sit[0]}</span></p><div className="prat"><i style={{ height: `${Math.min(100, (tem / 20) * 100)}%` }} /><em style={{ bottom: `${(min / 20) * 100}%` }}><b>mínimo</b></em></div><dl><div><dt>Dura</dt><dd>{dura === null ? 'não sai' : dura < 1 ? 'menos de 1 dia' : `${Math.floor(dura)} ${Math.floor(dura) === 1 ? 'dia' : 'dias'}`}</dd></div><div><dt>Comprar</dt><dd>{falta ? `${nf(falta)} kg` : 'nada'}</dd></div></dl></div></div>
}

export function QuadroSla() {
  const [s, setS] = useState<any>(null), [falhou, setFalhou] = useState(false)
  useEffect(() => { fetch('https://sistemas.estevamsouza.com.br/mcp/sla', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'sla_do_sistema', arguments: { endereco: LEGAL_URL } } }) }).then((r) => r.json()).then((r) => { const d = r?.result?.structuredContent; if (typeof d?.disponibilidade === 'number') setS(d); else setFalhou(true) }).catch(() => setFalhou(true)) }, [])
  return <p className="sla">{s ? <><b>{s.disponibilidade.toLocaleString('pt-BR', { maximumFractionDigits: 2 })}%</b> no ar nos últimos 30 dias, medido de fora a cada 5 minutos.</> : falhou ? 'A medição deste endereço ainda está começando. O número aparece aqui quando houver histórico.' : 'Lendo a medição'}</p>
}
