'use client'
import Link from 'next/link'
import { ArrowUpRight, Plus } from 'lucide-react'
import { Bento, Bloco, Colunas, Heroi, Leque, Linha, Mais, Medidor, Partes, Tile } from '@/components/painel/bento'
import { Falha, Lendo, Marca, useDados } from '@/components/ui'
import { useEu } from '@/lib/sessao'
import { useEstoque } from '@/lib/estoque'
import { supabase, todas } from '@/lib/supabase'
import { atras, chaveDia, diaHora, dinheiro, numero, porDia, quanto, TIPOS } from '@/lib/formato'

const SEM = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb']
const REAL = { t: 'moeda', m: 'brl' } as const

export default function Inicio() {
  const { eu, pode } = useEu(), gestao = pode('financial_view'), edita = pode('inventory_edit')
  const { produtos, repor, lendo, erro, reler } = useEstoque()
  const t = useDados(async () => {
    const [movs, caixa, pagar, pratos] = await Promise.all([
      todas<any>(() => supabase.from('movements').select('id, type, quantity, total_cost, notes, created_at, produtos(nome, unidade)').gte('created_at', atras(181)).order('created_at', { ascending: false }).order('id')),
      gestao ? todas<any>(() => supabase.from('financial_data').select('full_day, total').order('id')) : [],
      gestao ? todas<any>(() => supabase.from('daily_payments').select('final_amount').eq('payment_status', 'pendente').order('id')) : [],
      supabase.from('menu_items').select('id, disponivel').eq('ativo', true).then((r: any) => r.data || []),
    ])
    return { movs, pagar, pratos, caixa: caixa.map((x: any) => ({ quando: x.full_day.split('/').reverse().join('-'), v: Number(x.total) })) }
  }, [gestao])

  if (lendo || (t.lendo && !t.d)) return <Lendo linhas={7} />
  if (erro || !t.d) return <Falha texto={erro || t.erro} denovo={() => { reler(); t.reler() }} />
  const { movs, caixa, pagar, pratos } = t.d
  const vendas = movs.filter((m) => m.type === 'sale').map((m) => ({ quando: m.created_at as string, v: Number(m.total_cost || 0) }))
  const usaCaixa = gestao && caixa.length > 0, fonte = usaCaixa ? caixa : vendas
  const serie = porDia(180, fonte), soma = (l: { v: number }[]) => l.reduce((a, x) => a + x.v, 0)
  const m30 = soma(serie.slice(-30)), antes = soma(serie.slice(-60, -30)), dif = antes ? (m30 / antes - 1) * 100 : null
  const ultimo = usaCaixa ? [...caixa].sort((a, b) => b.quando.localeCompare(a.quando))[0].quando : null
  const valor = produtos.reduce((a, p) => a + p.current_stock * p.custo, 0), cats = new Map<string, number>()
  produtos.forEach((p) => { const k = p.categorias?.nome || 'Sem categoria'; cats.set(k, (cats.get(k) || 0) + p.current_stock * p.custo) })
  const semana = SEM.map((nome, i) => { const l = serie.filter((x) => x.v && new Date(`${x.d}T12:00:00`).getDay() === i); return { nome, valor: l.length ? soma(l) / l.length : 0 } })
  const emDia = produtos.length - repor.length, comCusto = produtos.filter((p) => p.custo > 0).length, comMin = produtos.filter((p) => p.min_stock > 0).length
  const custoRepor = repor.reduce((a, p) => a + Math.max(0, p.min_stock - p.current_stock) * p.custo, 0)

  return (
    <Bento>
      <Heroi nome={eu.name || eu.email} rotulo={usaCaixa ? 'Movimento em 30 dias' : 'Vendas em 30 dias'} valor={Math.round(m30)} fmt={REAL}
        frase={produtos.length ? repor.length ? `${repor.length} ${repor.length === 1 ? 'produto pede' : 'produtos pedem'} reposição.` : 'Nenhum produto abaixo do mínimo.' : 'Falta cadastrar os produtos. Os avisos e relatórios saem daí.'}
        nota={dif === null ? (ultimo && ultimo < chaveDia(new Date(Date.now() - 3 * 864e5)) ? `último dia lançado: ${ultimo.split('-').reverse().join('/')}` : undefined) : `${dif >= 0 ? '+' : ''}${dif.toFixed(0)}% sobre os 30 dias antes`} notaBoa={dif === null ? undefined : dif >= 0}
        dias={serie.slice(-30)} unidade={usaCaixa ? 'caixa por dia' : 'vendas por dia'}
        acoes={<>{edita && <Link href="/inventory?novo=1" className="bt cheio"><Plus size={16} />Novo produto</Link>}{edita && <Link href="/count" className="bt">Fazer contagem</Link>}{gestao && <Link href="/financial?novo=1" className="bt">Lançar o caixa</Link>}</>} />
      <Medidor titulo="Saúde do cadastro" href="/inventory" medidas={[
        { nome: 'Em dia', valor: emDia, total: produtos.length, texto: `${emDia} de ${produtos.length}`, nota: 'produtos acima do mínimo' },
        { nome: 'Custo', valor: comCusto, total: produtos.length, texto: `${comCusto} de ${produtos.length}`, nota: 'produtos com custo informado' },
        { nome: 'Mínimo', valor: comMin, total: produtos.length, texto: `${comMin} de ${produtos.length}`, nota: 'produtos com aviso de reposição' }]} />
      <Leque titulo="Para repor" acao={<Mais href="/purchases">Compras</Mais>} itens={repor.map((p) => ({ id: p.id, nome: p.nome, final: p.current_stock > 0 ? quanto(p.current_stock, p.unidade) : 'acabou', detalhe: p.min_stock ? `mínimo ${quanto(p.min_stock, p.unidade)}` : 'sem mínimo definido', valor: quanto(p.current_stock, p.unidade), href: `/inventory?produto=${p.id}` }))} />
      <Linha titulo={usaCaixa ? 'Caixa do dia' : 'Vendas registradas no estoque'} dias={serie} fmt={REAL} />
      <Partes titulo="Dinheiro parado por categoria" itens={[...cats].map(([nome, v]) => ({ nome, valor: v }))} fmt={REAL} total={dinheiro(valor)} />
      <Bloco titulo="Lista de compras" valor={numero(repor.length)} texto={custoRepor ? `${dinheiro(custoRepor)} para voltar ao mínimo` : 'itens abaixo do mínimo'} href="/purchases" chamada="Montar a lista" />
      <Colunas titulo="Média por dia da semana" itens={semana} fmt={REAL} nota={usaCaixa ? 'caixa, últimos 180 dias' : 'vendas, últimos 180 dias'} />
      <Tile titulo="Atalhos"><ul className="grid flex-1 content-between gap-1 text-[13.5px]">{([
        ['Pratos servindo', `${pratos.filter((p: any) => p.disponivel).length} de ${pratos.length}`, '/menu'],
        ...(gestao ? [['A pagar à equipe', dinheiro(pagar.reduce((a: number, p: any) => a + Number(p.final_amount), 0)), '/employees?aba=pagar']] : []),
        ['Movimentações em 30 dias', numero(movs.filter((m) => m.created_at >= atras(30)).length), '/movements'],
        ['Valor pelo preço de venda', dinheiro(produtos.reduce((a, p) => a + p.current_stock * p.preco, 0)), '/reports'],
      ] as string[][]).map(([n, v, h]) => <li key={n}><Link href={h} className="group flex items-center justify-between gap-3 rounded-[14px] py-2 hover:text-[var(--ac)]"><span className="text-tinta2 group-hover:text-inherit">{n}</span><span className="flex items-center gap-1 font-mono">{v}<ArrowUpRight size={13} aria-hidden /></span></Link></li>)}</ul></Tile>
      <Tile titulo="Últimas movimentações" acao={<Mais href="/movements" />} className="sm:col-span-2 lg:col-span-4">
        {movs.length ? <ul className="grid gap-x-8 lg:grid-cols-2">{movs.slice(0, 8).map((m) => <li key={m.id} className="flex items-center justify-between gap-3 border-t border-linha py-2.5 text-[13.5px]"><span className="min-w-0"><span className="block truncate font-medium">{m.produtos?.nome || 'Produto excluído'}</span><small className="block truncate text-tinta3">{diaHora(m.created_at)}{m.notes ? `, ${m.notes}` : ''}</small></span><Marca tom={m.type === 'in' ? 'bom' : m.type === 'out' ? 'medio' : ''}>{TIPOS[m.type]} {quanto(m.quantity, m.produtos?.unidade)}</Marca></li>)}</ul> : <p className="text-[13.5px] text-tinta2">Nada se moveu ainda. Entradas, vendas e retiradas aparecem aqui.</p>}
      </Tile>
    </Bento>
  )
}
