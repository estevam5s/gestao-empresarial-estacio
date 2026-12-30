import type { Metadata } from 'next'
import Link from 'next/link'
import { ArrowUpRight } from 'lucide-react'
import { Capa, Chamada, Olho, Titulo } from '@/components/site/pecas'
import { PASSOS } from '@/lib/site'
export const metadata: Metadata = { title: 'Primeiros passos', description: 'A ordem que dá menos retrabalho para começar a controlar o estoque do restaurante.', alternates: { canonical: '/primeiros-passos' } }
export default function P() { return <><Capa olho="Guia" linhas={['Primeiros', 'passos']} texto="Dá para começar com vinte produtos em uma tarde. Não espere cadastrar tudo." />
  <section className="sec"><div className="w"><ol className="cam">{PASSOS.map(([t, x, h], i) => <li key={t} data-sobe><b className="cam-n">{i + 1}</b><div><h2>{t}</h2><p>{x}</p></div><Link href={h} className="seta" aria-label={`Saiba mais: ${t}`}><ArrowUpRight size={24} /></Link></li>)}</ol></div></section>
  <section className="sec luz-e"><div className="w duo topo-d"><div><Olho>Rotina</Olho><Titulo linhas={['Quanto tempo', 'por dia']} /></div><div className="prosa" data-sobe><p><b>Todo dia:</b> dar entrada no que chegou, registrar perdas e lançar o caixa ao fechar.</p><p><b>Toda semana:</b> contar uma ou duas categorias, montar a compra e o plano dos pratos.</p><p><b>Todo mês:</b> olhar os relatórios, tirar do cardápio o que sobra pouco e baixar a cópia dos dados.</p></div></div></section><Chamada /></> }
