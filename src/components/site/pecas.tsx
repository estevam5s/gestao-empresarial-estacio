import Link from 'next/link'
import type { ReactNode } from 'react'
import { ArrowUpRight } from 'lucide-react'
import { Simbolo } from '@/components/marca'
import { MODULOS } from '@/lib/site'

export const Olho = ({ children, claro }: { children: ReactNode; claro?: boolean }) => <p className={`olho ${claro ? 'claro' : ''}`}><Simbolo size={19} />{children}</p>
/** Título em maiúsculas; cada linha sobe por trás de uma máscara. */
export function Titulo({ linhas, h = 2, className = '' }: { linhas: ReactNode[]; h?: 1 | 2; className?: string }) { const T = h === 1 ? 'h1' : 'h2'; return <T data-linhas className={className}>{linhas.map((l, i) => <span className="lin" key={i}><span>{l}</span></span>)}</T> }
export const Flor = ({ className = '' }: { className?: string }) => <svg className={`flor ${className}`} viewBox="0 0 100 100" aria-hidden>{[45, 135, 225, 315].map((g) => <path key={g} transform={`rotate(${g} 50 50)`} d="M50 48C36 40 35 13 50 5 65 13 64 40 50 48Z" />)}</svg>
export const Rabisco = ({ className = '' }: { className?: string }) => <svg data-risca className={`rabisco ${className}`} viewBox="0 0 120 96" aria-hidden><path d="M4 86c18 8 34-4 28-20-8 6-2 18 12 12 18-8 14-26 6-32-8 8 6 18 18 8 14-12 10-28 2-32-6 10 12 14 20 2 6-9 6-14 4-20" /></svg>
export const Botao = ({ href, children, linha }: { href: string; children: ReactNode; linha?: boolean }) => <Link href={href} className={`bo ${linha ? 'linha' : ''}`}><span data-t={typeof children === 'string' ? children : undefined}>{children}</span></Link>
export const Octogono = ({ href, children }: { href: string; children: ReactNode }) => <Link href={href} className="oct"><svg viewBox="0 0 160 160" aria-hidden><path strokeWidth="26" strokeLinejoin="round" stroke="var(--l)" d="M54.4 18.1h51.2l36.3 36.3v51.2l-36.3 36.3H54.4l-36.3-36.3V54.4Z" /></svg><i><ArrowUpRight size={21} /></i><b>{children}</b></Link>
export function SeloGira({ href, texto, rotulo }: { href: string; texto: string; rotulo: string }) { return <Link href={href} className="gira" aria-label={rotulo}><svg viewBox="0 0 140 140" aria-hidden><defs><path id="volta" d="M70 70m-50 0a50 50 0 1 1 100 0a50 50 0 1 1-100 0" /></defs><text><textPath href="#volta" textLength="306">{texto}</textPath></text></svg><ArrowUpRight size={30} strokeWidth={1.6} aria-hidden /></Link> }
const Ast = () => <svg viewBox="0 0 40 40" aria-hidden><path d="M20 3v34M5.3 11.500l29.4 17M5.3 28.500l29.4-17" /></svg>
export function Faixa({ itens }: { itens: string[] }) { const l = (k: number) => <ul key={k} aria-hidden={k > 0}>{itens.map((x) => <li key={x}>{x}<Ast /></li>)}</ul>; return <div className="faixa-l"><div>{[0, 1, 2].map(l)}</div></div> }
export function Pilulas({ itens }: { itens: [string, string][] }) { const l = (k: number) => <ul key={k} aria-hidden={k > 0}>{itens.map(([n, f]) => <li key={n}><img src={`/site/${f}-p.webp`} alt="" width="60" height="60" loading="lazy" />{n}</li>)}</ul>; return <div className="pils"><div>{[0, 1, 2].map(l)}</div></div> }
/** Topo das páginas internas. */
export function Capa({ olho, linhas, texto, children }: { olho: string; linhas: ReactNode[]; texto?: ReactNode; children?: ReactNode }) {
  return <header className="capa luz-e"><div className="w"><Olho claro>{olho}</Olho><Titulo h={1} linhas={linhas} />{texto && <p data-sobe className="capa-t">{texto}</p>}{children && <div data-sobe className="capa-a">{children}</div>}<Flor className="capa-f" /></div></header>
}
export function Servicos({ itens = MODULOS }: { itens?: typeof MODULOS }) {
  return <ul className="servs">{itens.map((m) => <li key={m.id} data-sobe><Link href={`/recursos/${m.id}`} className="serv"><span className="serv-m"><h3>{m.titulo}</h3><span className="tags">{m.etiquetas.map((t) => <i key={t}>#{t}</i>)}</span></span><span className="serv-r">{m.resumo}</span><img src={`/site/tela-${m.tela.replace('/', '-')}.webp`} alt="" loading="lazy" width="760" height="475" /><span className="seta"><ArrowUpRight size={24} /></span></Link></li>)}</ul>
}
export function Chamada({ linhas = ['Entre com a', 'sua conta'], texto = 'Quem administra o restaurante cria o acesso. Se você ainda não tem o seu, peça a essa pessoa.' }: { linhas?: ReactNode[]; texto?: string }) {
  return <section className="luz-d chama"><div className="w"><Titulo linhas={linhas} /><p data-sobe>{texto}</p><div data-sobe className="capa-a"><Botao href="/login">Entrar no painel</Botao><Botao href="/contato" linha>Falar com o responsável</Botao></div></div></section>
}
/** [texto](endereço) e `código` dentro dos documentos. */
export function Texto({ t }: { t: string }) { return <>{t.split(/(\[[^\]]+\]\([^)]+\)|`[^`]+`)/).map((x, i) => { const m = /^\[([^\]]+)\]\(([^)]+)\)$/.exec(x); return m ? (m[2].startsWith('/') ? <Link key={i} href={m[2]}>{m[1]}</Link> : <a key={i} href={m[2]} rel="noopener">{m[1]}</a>) : x[0] === '`' ? <code key={i}>{x.slice(1, -1)}</code> : x })}</> }
