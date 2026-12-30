import type { Metadata } from 'next'
import { Capa, Chamada } from '@/components/site/pecas'
import { NOVIDADES } from '@/lib/site'
export const metadata: Metadata = { title: 'Novidades', description: 'O que mudou em cada versão do sistema.', alternates: { canonical: '/novidades' } }
export default function P() { return <><Capa olho="Versões" linhas={['O que', 'mudou']} /><section className="sec"><div className="w"><ol className="nov">{NOVIDADES.map((n) => <li key={n.versao} data-sobe><div><b>{n.versao}</b><time>{n.data}</time></div><div><h2>{n.titulo}</h2><ul>{n.itens.map((x) => <li key={x}>{x}</li>)}</ul></div></li>)}</ol></div></section><Chamada /></> }
