import type { Metadata } from 'next'
import Link from 'next/link'
import { notFound } from 'next/navigation'
import { ArrowLeft, ArrowRight } from 'lucide-react'
import { Botao, Capa, Olho, Titulo } from '@/components/site/pecas'
import { MODULOS } from '@/lib/site'
type P = { params: Promise<{ id: string }> }
export const dynamicParams = false
export const generateStaticParams = () => MODULOS.map((m) => ({ id: m.id }))
export async function generateMetadata({ params }: P): Promise<Metadata> { const { id } = await params, m = MODULOS.find((x) => x.id === id); return m ? { title: m.titulo, description: m.resumo, alternates: { canonical: `/recursos/${m.id}` } } : {} }
export default async function Pagina({ params }: P) {
  const { id } = await params, i = MODULOS.findIndex((x) => x.id === id), m = MODULOS[i]; if (!m) notFound()
  const ant = MODULOS[(i + MODULOS.length - 1) % MODULOS.length], prox = MODULOS[(i + 1) % MODULOS.length]
  return <><Capa olho="Recursos" linhas={[m.titulo]} texto={m.resumo}><span className="tags">{m.etiquetas.map((t) => <i key={t}>#{t}</i>)}</span></Capa>
    <section className="sec"><div className="w"><figure className="tela" data-sobe><div className="tela-b" aria-hidden><i /><i /><i /></div><img src={`/site/tela-${m.tela.replace('/', '-')}.webp`} alt={`Tela ${m.titulo} do painel`} width="1280" height="800" /><figcaption>Tela do sistema, com dados de exemplo.</figcaption></figure>
      <div className="duo topo-d"><div><Olho>Para que serve</Olho><p className="lead" data-sobe>{m.texto}</p></div><ol className="passos">{m.passos.map((p, k) => <li key={p} data-sobe><b>{k + 1}</b>{p}</li>)}</ol></div>
      <ul className="quatro">{m.itens.map(([t, x]) => <li key={t} data-sobe><h2>{t}</h2><p>{x}</p></li>)}</ul>
      <p className="nao" data-sobe><b>O que ele não faz</b>{m.nao}</p>
      <nav className="vz" aria-label="Outros recursos"><Link href={`/recursos/${ant.id}`}><ArrowLeft size={20} /><span><small>Anterior</small>{ant.titulo}</span></Link><Link href={`/recursos/${prox.id}`}><span><small>Próximo</small>{prox.titulo}</span><ArrowRight size={20} /></Link></nav></div></section>
    <section className="sec luz-e fino"><div className="w centro"><Titulo linhas={['Veja com os seus números']} /><div className="capa-a" data-sobe><Botao href="/login">Entrar no painel</Botao><Botao href="/recursos" linha>Todos os recursos</Botao></div></div></section></>
}
