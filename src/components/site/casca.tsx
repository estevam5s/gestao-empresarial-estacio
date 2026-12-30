'use client'
import { useEffect, useMemo, useRef, useState } from 'react'
import Link from 'next/link'
import { usePathname, useRouter } from 'next/navigation'
import { ChevronDown, Search, X } from 'lucide-react'
import { Simbolo } from '@/components/marca'
import { MENU_SITE, MODULOS, PAGINAS, PERGUNTAS, SITE } from '@/lib/site'
import { LEGAL } from '@/lib/legal'
import { limpa } from '@/lib/formato'
import { Botao, Titulo } from './pecas'

export const Marca = ({ size = 34 }: { size?: number }) => <Link href="/" className="marca" aria-label={`${SITE.nome}, página inicial`}><Simbolo size={size} caixa="#cef12b" /><span>Gestão de<br />Estoque</span></Link>

function Busca({ fechar }: { fechar: () => void }) {
  const ref = useRef<HTMLDialogElement>(null), router = useRouter(), [q, setQ] = useState('')
  useEffect(() => { ref.current?.showModal() }, [])
  const l = useMemo(() => { const tudo = [...PAGINAS.map(([n, h, p]) => ({ n, h, p, t: 'Página' })), ...PERGUNTAS.flatMap((g) => g.itens.map(([n, p]) => ({ n, h: '/perguntas', p, t: 'Pergunta' }))), ...LEGAL.map((d) => ({ n: d.titulo, h: `/legal/${d.slug}`, p: d.resumo, t: 'Documento' }))]; return q.trim() ? tudo.filter((x) => limpa(`${x.n} ${x.p}`).includes(limpa(q.trim()))).slice(0, 12) : tudo.slice(1, 8) }, [q])
  return <dialog ref={ref} className="busca" aria-label="Buscar no site" onCancel={(e) => { e.preventDefault(); fechar() }} onPointerDown={(e) => e.target === ref.current && fechar()}><form onSubmit={(e) => { e.preventDefault(); if (l[0]) { fechar(); router.push(l[0].h) } }}><Search size={20} aria-hidden /><input autoFocus value={q} onChange={(e) => setQ(e.target.value)} placeholder="O que você procura?" aria-label="O que você procura?" /><button type="button" onClick={fechar} aria-label="Fechar"><X size={20} /></button></form><ul>{l.map((x) => <li key={x.h + x.n}><Link href={x.h} onClick={fechar}>{x.n}<small>{x.t}</small></Link></li>)}{!l.length && <li className="nada">Nada com essa palavra.</li>}</ul></dialog>
}

export function Topo() {
  const path = usePathname(), [desceu, setDesceu] = useState(false), [aberto, setAberto] = useState(false), [busca, setBusca] = useState(false), [sub, setSub] = useState('')
  useEffect(() => { const f = () => setDesceu(scrollY > 60); f(); addEventListener('scroll', f, { passive: true }); return () => removeEventListener('scroll', f) }, [])
  useEffect(() => { setAberto(false); setSub('') }, [path])
  useEffect(() => { if (!aberto && !sub) return; const k = (e: KeyboardEvent) => { if (e.key === 'Escape') { setAberto(false); setSub('') } }; addEventListener('keydown', k); return () => removeEventListener('keydown', k) }, [aberto, sub])
  return <>
    <a href="#conteudo" className="pula">Ir para o conteúdo</a>
    <header className={`topo ${desceu ? 'fixo' : ''}`}><div className="topo-b"><Marca />
      <nav aria-label="Principal"><ul>{MENU_SITE.map((m) => <li key={m.nome} className={sub === m.nome ? 'ab' : ''} onPointerEnter={(e) => e.pointerType === 'mouse' && setSub(m.sub ? m.nome : '')} onPointerLeave={(e) => e.pointerType === 'mouse' && setSub('')}><Link href={m.href} aria-current={path === m.href || path.startsWith(`${m.href}/`) ? 'page' : undefined}>{m.nome}</Link>{m.sub && <><button aria-label={`Abrir ${m.nome}`} aria-expanded={sub === m.nome} onClick={() => setSub(sub === m.nome ? '' : m.nome)}><ChevronDown size={15} /></button><div className={`sub ${m.sub.length > 6 ? 'duas' : ''}`}><ul>{m.sub.map(([n, h]) => <li key={h}><Link href={h} onClick={() => setSub('')}>{n}</Link></li>)}</ul></div></>}</li>)}</ul></nav>
      <div className="topo-a"><button className="ico" aria-label="Buscar no site" onClick={() => setBusca(true)}><Search size={21} /></button><i /><Botao href="/login">Entrar</Botao><button className="ico ham" aria-label="Abrir menu" aria-expanded={aberto} onClick={() => setAberto(true)}><span /><span /><span /></button></div></div></header>
    {busca && <Busca fechar={() => setBusca(false)} />}
    {aberto && <div className="gav"><button className="veu" aria-label="Fechar menu" onClick={() => setAberto(false)} /><aside role="dialog" aria-modal="true" aria-label="Menu"><div className="gav-t"><Marca /><button className="ico" autoFocus aria-label="Fechar" onClick={() => setAberto(false)}><X size={22} /></button></div><ul className="gav-m">{MENU_SITE.map((m) => <li key={m.nome}><Link href={m.href} onClick={() => setAberto(false)}>{m.nome}</Link>{m.sub && <ul>{m.sub.map(([n, h]) => <li key={h}><Link href={h} onClick={() => setAberto(false)}>{n}</Link></li>)}</ul>}</li>)}</ul><Botao href="/login">Entrar no painel</Botao></aside></div>}
  </>
}

function Situacao() {
  const [s, setS] = useState<'...' | 'sim' | 'nao'>('...')
  useEffect(() => { let v = true; const f = () => fetch('/healthz', { cache: 'no-store' }).then((r) => v && setS(r.ok ? 'sim' : 'nao')).catch(() => v && setS('nao')); f(); const i = setInterval(f, 60000); return () => { v = false; clearInterval(i) } }, [])
  return <p className={`sit ${s}`}><i />{s === '...' ? 'Conferindo o servidor' : s === 'sim' ? 'No ar agora' : 'O servidor não respondeu'}</p>
}
export function Rodape() {
  return <footer className="rod luz-r"><div className="w"><Link href="/contato" className="grande"><Titulo linhas={['Fale comigo']} /></Link>
    <div className="rod-g"><div><Marca size={40} /><p>Um sistema para restaurante saber o que tem, o que custa e o que falta, com o nome de quem mexeu.</p><Situacao /></div>
      <div><h3>Recursos</h3><ul>{MODULOS.slice(0, 7).map((m) => <li key={m.id}><Link href={`/recursos/${m.id}`}>{m.titulo}</Link></li>)}<li><Link href="/recursos">Todos os recursos</Link></li></ul></div>
      <div><h3>Ajuda</h3><ul>{PAGINAS.slice(-9, -1).map(([n, h]) => <li key={h}><Link href={h}>{n}</Link></li>)}</ul></div>
      <div><h3>Documentos</h3><ul>{LEGAL.map((d) => <li key={d.slug}><Link href={`/legal/${d.slug}`}>{d.titulo}</Link></li>)}</ul></div></div>
    <p className="fim">Feito por <a href={SITE.autor} rel="noopener">Estevam Souza</a>, em Florianópolis. 2026.</p></div></footer>
}
