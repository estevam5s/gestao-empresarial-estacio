import type { Metadata } from 'next'
import Link from 'next/link'
import { notFound } from 'next/navigation'
import { Capa, Texto } from '@/components/site/pecas'
import { QuadroSla } from '@/components/site/vivos'
import { docLegal, LEGAL, LEGAL_DATA, LEGAL_ISO } from '@/lib/legal'
type P = { params: Promise<{ slug: string }> }
export const dynamicParams = false
export const generateStaticParams = () => LEGAL.map((d) => ({ slug: d.slug }))
export async function generateMetadata({ params }: P): Promise<Metadata> { const d = docLegal((await params).slug); return d ? { title: d.titulo, description: d.resumo, alternates: { canonical: `/legal/${d.slug}` } } : {} }
export default async function Pagina({ params }: P) {
  const d = docLegal((await params).slug); if (!d) notFound()
  return <><Capa olho="Documentos" linhas={[d.titulo]} texto={d.resumo} /><section className="sec"><div className="w doc-g"><article className="doc"><p className="doc-d">Atualizado em <time dateTime={LEGAL_ISO}>{LEGAL_DATA}</time></p>{d.slug === 'sla' && <QuadroSla />}{d.secoes.map((s) => <section key={s.h}><h2>{s.h}</h2>{s.p?.map((p) => <p key={p}><Texto t={p} /></p>)}{s.l && <ul>{s.l.map((x) => <li key={x}><Texto t={x} /></li>)}</ul>}</section>)}</article><nav aria-label="Outros documentos"><h2>Outros documentos</h2><ul>{LEGAL.map((x) => <li key={x.slug}><Link href={`/legal/${x.slug}`} aria-current={x.slug === d.slug ? 'page' : undefined}>{x.titulo}</Link></li>)}</ul></nav></div></section></>
}
