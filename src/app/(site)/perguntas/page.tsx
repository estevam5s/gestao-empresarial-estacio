import type { Metadata } from 'next'
import { Plus } from 'lucide-react'
import { Botao, Capa, Olho, Titulo } from '@/components/site/pecas'
import { PERGUNTAS } from '@/lib/site'
export const metadata: Metadata = { title: 'Perguntas', description: 'Acesso, estoque, dinheiro e dados: as dúvidas mais comuns, respondidas sem rodeio.', alternates: { canonical: '/perguntas' } }
export default function P() { return <><Capa olho="Ajuda" linhas={['Perguntas']} texto="Inclusive sobre o que o sistema não faz." />{PERGUNTAS.map((g, i) => <section key={g.grupo} className={`sec fino ${i % 2 ? 'luz-e' : ''}`}><div className="w duo topo-d"><Titulo linhas={[g.grupo]} /><div className="perg">{g.itens.map(([p, r], k) => <details key={p} data-sobe name={g.grupo} open={!k}><summary>{p}<Plus size={20} aria-hidden /></summary><p>{r}</p></details>)}</div></div></section>)}
  <section className="sec luz-d chama"><div className="w centro"><Olho>Não achou?</Olho><Titulo linhas={['Pergunte direto']} /><div className="capa-a" data-sobe><Botao href="/contato">Ir para o contato</Botao></div></div></section></> }
