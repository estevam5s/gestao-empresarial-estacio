'use client'
import { useEffect, useState } from 'react'
import { Copy, Trash2 } from 'lucide-react'
import { Campo, Topo, useAviso, useGravar } from '@/components/ui'
import { servidor, useEu } from '@/lib/sessao'
import { useEstoque } from '@/lib/estoque'
import { supabase, todas } from '@/lib/supabase'
import { atras, diaHora } from '@/lib/formato'
import { marcar } from '@/lib/texto'

type Resp = { id: number; titulo: string; texto: string; quando: string }
type Fonte = 'estoque' | 'vendas' | 'cardapio' | 'caixa'
const PRONTAS: { nome: string; sobre: string; texto: string; dados: Fonte[]; gestao?: boolean }[] = [
  { nome: 'O que comprar esta semana', sobre: 'Lista em tabela, começando pelo que acabou.', texto: 'Monte a lista de compras da semana, em tabela, com quantidade e custo estimado, começando pelo que acabou. Use a saída dos últimos 30 dias e o mínimo de cada produto.', dados: ['estoque', 'vendas'] },
  { nome: 'Dinheiro parado', sobre: 'O que está na prateleira sem sair.', texto: 'Quais produtos têm mais dinheiro parado em relação ao que sai? Diga o que fazer com os principais.', dados: ['estoque', 'vendas'] },
  { nome: 'Pratos que rendem pouco', sobre: 'Custo contra preço, prato por prato.', texto: 'Compare custo e preço dos pratos. Aponte os que sobram menos e o preço que daria a sobra desejada.', dados: ['cardapio'] },
  { nome: 'Como vai o caixa', sobre: 'Dias fortes, meses melhores e o que mudou.', texto: 'Resuma o movimento: dias mais fortes da semana, meses melhores e piores, e o que mudou nos últimos 30 dias registrados.', dados: ['caixa'], gestao: true },
]
export default function Analise() {
  const { pode, eu, ajustes } = useEu(), { produtos } = useEstoque(), { gravar, ocupado, erro } = useGravar(), avisar = useAviso(), CHAVE = `estoque-ia-${eu.id}`
  const [pergunta, setPergunta] = useState(''), [l, setL] = useState<Resp[]>([])
  useEffect(() => { try { setL(JSON.parse(sessionStorage.getItem(CHAVE) || '[]')) } catch {} }, [CHAVE])
  const guardar = (n: Resp[]) => { setL(n); sessionStorage.setItem(CHAVE, JSON.stringify(n.slice(0, 10))) }
  async function juntar(q: Fonte[]) {
    const d: any = { hoje: new Date().toLocaleDateString('pt-BR') }
    if (q.includes('estoque')) d.estoque = { colunas: 'nome|unidade|hoje|minimo|custo|preco', linhas: produtos.slice(0, 250).map((p) => [p.nome, p.unidade, p.current_stock, p.min_stock, p.custo, p.preco].join('|')) }
    if (q.includes('vendas')) { const m: Record<string, number> = {}; (await todas<any>(() => supabase.from('movements').select('quantity, produtos(nome)').neq('type', 'in').gte('created_at', atras(30)).order('created_at').order('id'))).forEach((x) => { const n = x.produtos?.nome; if (n) m[n] = Math.round(((m[n] || 0) + Number(x.quantity)) * 1000) / 1000 }); d.saiu_em_30_dias = m }
    if (q.includes('cardapio')) d.pratos = (await supabase.from('menu_items').select('nome, custo_ingredientes, preco_venda').eq('ativo', true).limit(200)).data
    if (q.includes('caixa')) {
      const iso = (await todas<any>(() => supabase.from('financial_data').select('full_day, total').order('id'), 6)).map((x) => ({ d: x.full_day.split('/').reverse().join('-') as string, t: Number(x.total) })).sort((a, b) => a.d.localeCompare(b.d)), mes: Record<string, number> = {}, sem: Record<string, number[]> = {}
      iso.forEach((x) => { mes[x.d.slice(0, 7)] = Math.round((mes[x.d.slice(0, 7)] || 0) + x.t); (sem[new Date(`${x.d}T12:00:00`).toLocaleDateString('pt-BR', { weekday: 'long' })] ||= []).push(x.t) })
      d.caixa = { total_por_mes: mes, media_por_dia_da_semana: Object.fromEntries(Object.entries(sem).map(([k, v]) => [k, Math.round(v.reduce((a, b) => a + b, 0) / v.length)])), ultimos_60_dias: iso.slice(-60).map((x) => `${x.d}: ${x.t}`) }
    }
    return d
  }
  const pedir = (titulo: string, texto: string, dados: Fonte[]) => gravar(async () => { const r = await servidor<{ texto: string }>('ia', 'POST', { pedido: `Pedido: ${texto}\n\nDados do sistema:\n${JSON.stringify(await juntar(dados))}` }); guardar([{ id: Date.now(), titulo, texto: r.texto, quando: new Date().toISOString() }, ...l]); setPergunta('') })
  return <>
    <Topo titulo="Análise com IA" texto="A IA lê os números do sistema e responde. Confira antes de decidir: ela pode errar. Dados de funcionários não são enviados." />
    <div className="bento grid gap-3 sm:grid-cols-2 xl:grid-cols-4">{PRONTAS.filter((a) => !a.gestao || pode('financial_view')).map((a) => <button key={a.nome} disabled={ocupado} onClick={() => pedir(a.nome, a.texto, a.dados)} className="grid min-h-[128px] content-between gap-4 rounded-[26px] border border-linha bg-cd p-5 text-left transition-[border-color,transform] hover:-translate-y-0.5 hover:border-[var(--ac)] disabled:opacity-50"><b className="text-[16px] font-semibold leading-snug">{a.nome}</b><span className="text-[13px] text-tinta2">{a.sobre}</span></button>)}</div>
    <form className="mt-3 rounded-[26px] border border-linha bg-cd p-5" onSubmit={(e) => { e.preventDefault(); const p = pergunta.trim(); if (p) pedir(p, p, pode('financial_view') && /caixa|movimento|fatur|m[eê]s/i.test(p) ? ['estoque', 'vendas', 'caixa'] : /prato|card[aá]pio|receita/i.test(p) ? ['estoque', 'cardapio'] : ['estoque', 'vendas']) }}><Campo rotulo="Ou escreva a sua pergunta"><textarea rows={3} maxLength={600} value={pergunta} onChange={(e) => setPergunta(e.target.value)} placeholder="O que está parado há muito tempo?" /></Campo><div className="mt-3 flex flex-wrap items-center gap-3"><button className="bt cheio" disabled={ocupado || !pergunta.trim()}>{ocupado ? 'Lendo os números' : 'Perguntar'}</button><span className="text-[12.5px] text-tinta3">{ocupado ? 'Leva até um minuto.' : 'Até 40 perguntas por hora.'}</span></div></form>
    {ocupado && <div className="mt-3 grid gap-3 rounded-[26px] border border-linha bg-cd p-5" role="status" aria-label="Montando a resposta">{[90, 74, 82].map((w) => <i key={w} className="skeleton block h-4 rounded-full" style={{ width: `${w}%` }} />)}</div>}
    {erro && !ocupado && <p className="erro mt-3" role="alert">{erro}</p>}
    {l.map((x) => <article key={x.id} className="mt-3 rounded-[26px] border border-linha bg-cd p-5 sm:p-6"><header className="mb-4 flex flex-wrap items-start justify-between gap-3"><div><h2 className="text-[17px] font-semibold">{x.titulo}</h2><p className="text-[12.5px] text-tinta3">{diaHora(x.quando)}</p></div><div className="flex gap-1.5"><button className="bt p" onClick={() => navigator.clipboard.writeText(x.texto).then(() => avisar('Resposta copiada.'), () => avisar('O navegador não deixou copiar.', false))}><Copy size={14} />Copiar</button><button className="bt p" aria-label="Tirar esta resposta" onClick={() => guardar(l.filter((y) => y.id !== x.id))}><Trash2 size={14} /></button></div></header><div className="resp-ia max-w-[80ch]" dangerouslySetInnerHTML={{ __html: marcar(x.texto) }} /></article>)}
  </>
}
