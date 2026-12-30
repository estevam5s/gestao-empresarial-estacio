'use client'
import { useMemo, useState } from 'react'
import { FileSpreadsheet, FileText } from 'lucide-react'
import { Tile } from '@/components/painel/bento'
import { Abas, Dado, Falha, Lendo, Marca, Topo, useDados, useGravar, Vazio } from '@/components/ui'
import { useEstoque } from '@/lib/estoque'
import { useEu } from '@/lib/sessao'
import { supabase, todas } from '@/lib/supabase'
import { atras, br, chaveDia, diaHora, dinheiro, numero, planilha, quanto, TIPOS, emDias } from '@/lib/formato'

const COR: Record<string, string> = { in: 'var(--c6)', sale: 'var(--btn)', out: 'var(--c2)' }, NOME: Record<string, string> = { in: 'Entradas', sale: 'Vendas', out: 'Outras saídas' }
function Barras({ movs, dias }: { movs: any[]; dias: number }) {
  const [h, setH] = useState<number | null>(null), mensal = dias > 90
  const g = useMemo(() => {
    const m = new Map<string, Record<string, number>>()
    if (mensal) for (let i = 11; i >= 0; i--) { const d = new Date(); d.setDate(1); d.setMonth(d.getMonth() - i); m.set(chaveDia(d).slice(0, 7), { in: 0, sale: 0, out: 0 }) }
    else for (let i = dias - 1; i >= 0; i--) { const d = new Date(); d.setDate(d.getDate() - i); m.set(chaveDia(d), { in: 0, sale: 0, out: 0 }) }
    movs.forEach((x) => { const k = chaveDia(new Date(x.created_at)).slice(0, mensal ? 7 : 10), v = m.get(k); if (v) v[x.type] += Number(x.total_cost || 0) })
    return [...m].map(([k, v]) => ({ k: mensal ? `${k.slice(5)}/${k.slice(2, 4)}` : br(k).slice(0, 5), ...v })) as { k: string; in: number; sale: number; out: number }[]
  }, [movs, dias, mensal])
  const max = Math.max(1, ...g.map((x) => Math.max(x.in, x.sale + x.out))), x = h === null ? null : g[h]
  return <Tile titulo={`Entradas e saídas por ${mensal ? 'mês' : 'dia'}`} className="mb-3" acao={<div className="flex flex-wrap gap-3 text-[12px] text-tinta2">{['in', 'sale', 'out'].map((t) => <span key={t} className="flex items-center gap-1.5"><i className="size-2 rounded-full" style={{ background: COR[t] }} />{NOME[t]}</span>)}</div>}>
    <p className="min-h-5 font-mono text-[12.5px]">{x ? `${x.k}: entrou ${dinheiro(x.in)}, vendeu ${dinheiro(x.sale)}, outras saídas ${dinheiro(x.out)}` : 'passe o mouse para ver cada valor'}</p>
    <div className="mt-3 flex h-[230px] items-end gap-[3px]" role="img" aria-label="Valor de entradas, vendas e outras saídas no período" onPointerLeave={() => setH(null)}>{g.map((y, i) => <span key={y.k} onPointerEnter={() => setH(i)} className="flex h-full min-w-0 flex-1 items-end justify-center gap-px rounded-[6px] transition-opacity" style={{ opacity: h === null || h === i ? 1 : 0.35 }}><i className="w-1/2 max-w-5 rounded-t-[4px] transition-[height] duration-700" style={{ height: `${(y.in / max) * 100}%`, background: COR.in }} /><span className="flex w-1/2 max-w-5 flex-col justify-end overflow-hidden rounded-t-[4px] transition-[height] duration-700" style={{ height: `${((y.sale + y.out) / max) * 100}%` }}><i style={{ flex: y.out || 0, background: COR.out }} /><i style={{ flex: y.sale || 0, background: COR.sale }} /></span></span>)}</div>
    <div className="mt-2 flex justify-between font-mono text-[11px] text-tinta3"><span>{g[0]?.k}</span><span>{g[Math.floor(g.length / 2)]?.k}</span><span>{g[g.length - 1]?.k}</span></div></Tile>
}

export default function Relatorios() {
  const [dias, setDias] = useState<'7' | '30' | '90' | '365'>('30'), { produtos, repor } = useEstoque(), { gravar, ocupado } = useGravar(), { ajustes } = useEu(), n = Number(dias)
  const { d, erro, lendo, reler } = useDados(() => todas<any>(() => supabase.from('movements').select('id, product_id, type, quantity, new_stock, total_cost, notes, created_at, produtos(nome, custo, unidade), admin_users(name)').gte('created_at', atras(n)).order('created_at', { ascending: false }).order('id')), [dias])
  const movs = d || [], s = (t: string, c: string) => movs.filter((m) => m.type === t).reduce((a, m) => a + Number(m[c] || 0), 0)
  const t = { vendido: s('sale', 'total_cost'), comprado: s('in', 'total_cost'), saidas: s('out', 'total_cost'), ganho: s('sale', 'total_cost') - movs.filter((m) => m.type === 'sale').reduce((a, m) => a + Number(m.quantity) * Number(m.produtos?.custo || 0), 0) }
  const vendidos = useMemo(() => { const m = new Map<string, { nome: string; un: string; q: number; v: number }>(); movs.filter((x) => x.type === 'sale').forEach((x) => { const a = m.get(x.product_id) || { nome: x.produtos?.nome || 'Produto excluído', un: x.produtos?.unidade || '', q: 0, v: 0 }; a.q += Number(x.quantity); a.v += Number(x.total_cost || 0); m.set(x.product_id, a) }); return [...m.values()].sort((a, b) => b.v - a.v) }, [d]) // eslint-disable-line react-hooks/exhaustive-deps
  const saiu = useMemo(() => { const m = new Map<string, number>(); movs.filter((x) => x.type !== 'in').forEach((x) => m.set(x.product_id, (m.get(x.product_id) || 0) + Number(x.quantity))); return m }, [d]) // eslint-disable-line react-hooks/exhaustive-deps
  const duracao = produtos.filter((p) => saiu.has(p.id)).map((p) => { const media = saiu.get(p.id)! / n; return { p, media, dura: p.current_stock / media } }).sort((a, b) => a.dura - b.dura)
  const parados = produtos.filter((p) => !saiu.has(p.id) && p.current_stock > 0 && p.custo > 0).sort((a, b) => b.current_stock * b.custo - a.current_stock * a.custo)
  /** Curva ABC: A soma 80% da venda, B vai até 95%, C é o resto. */
  let acum = 0; const totalV = vendidos.reduce((a, x) => a + x.v, 0), abc = vendidos.map((x) => { const c = acum < totalV * 0.8 ? 'A' : acum < totalV * 0.95 ? 'B' : 'C'; acum += x.v; return { ...x, c } })
  const pdf = () => gravar(async () => {
    const [{ default: Pdf }, { default: tabela }] = await Promise.all([import('jspdf'), import('jspdf-autotable')]), doc = new Pdf(), cab = { fillColor: [15, 20, 26] as [number, number, number] }
    doc.setFontSize(17); doc.text(ajustes.nome ? `Estoque de ${ajustes.nome}` : 'Relatório do estoque', 14, 18); doc.setFontSize(10); doc.text(`Últimos ${dias} dias, gerado em ${diaHora(new Date())}`, 14, 25)
    tabela(doc, { startY: 31, head: [['Vendido', 'Entrou', 'Perdas e uso', 'Ganho sobre o custo']], body: [[dinheiro(t.vendido), dinheiro(t.comprado), dinheiro(t.saidas), dinheiro(t.ganho)]], headStyles: cab })
    tabela(doc, { head: [['Mais vendidos', 'Classe', 'Quantidade', 'Vendido']], body: abc.slice(0, 20).map((p) => [p.nome, p.c, quanto(p.q, p.un), dinheiro(p.v)]), headStyles: cab })
    tabela(doc, { head: [['Para repor', 'Hoje', 'Mínimo']], body: repor.map((p) => [p.nome, quanto(p.current_stock, p.unidade), numero(p.min_stock)]), headStyles: cab })
    tabela(doc, { head: [['Parados no período', 'Hoje', 'Dinheiro parado']], body: parados.slice(0, 20).map((p) => [p.nome, quanto(p.current_stock, p.unidade), dinheiro(p.current_stock * p.custo)]), headStyles: cab })
    doc.save(`estoque-${dias}-dias-${chaveDia()}.pdf`)
  }, 'PDF baixado.')
  return <>
    <Topo titulo="Relatórios" texto="Do que entrou, saiu e foi vendido, com os números do próprio estoque."><button className="bt" disabled={!movs.length} onClick={() => planilha(`estoque-${dias}-dias`, { Movimentações: movs.map((m) => ({ Quando: diaHora(m.created_at), Produto: m.produtos?.nome, Tipo: TIPOS[m.type], Quantidade: Number(m.quantity), Ficou: Number(m.new_stock), Valor: Number(m.total_cost || 0), Quem: m.admin_users?.name || '', Observação: m.notes || '' })), 'Mais vendidos': abc.map((p) => ({ Produto: p.nome, Classe: p.c, Quantidade: p.q, Vendido: p.v })), Estoque: produtos.map((p) => ({ Produto: p.nome, Hoje: p.current_stock, Mínimo: p.min_stock, Unidade: p.unidade, Preço: p.preco, Custo: p.custo })) })}><FileSpreadsheet size={16} />Excel</button><button className="bt" disabled={ocupado || !d} onClick={pdf}><FileText size={16} />{ocupado ? 'Montando' : 'PDF'}</button></Topo>
    <div className="mb-3"><Abas nome="Período" valor={dias} mudar={setDias} opcoes={[['7', '7 dias'], ['30', '30 dias'], ['90', '90 dias'], ['365', '1 ano']]} /></div>
    {erro && <Falha texto={erro} denovo={reler} />}
    {lendo && !d ? <Lendo /> : <div className={lendo ? 'opacity-50 transition-opacity' : ''}>
      <div className="bento mb-3 grid grid-cols-2 gap-3 lg:grid-cols-4"><Dado rotulo="Vendido" valor={dinheiro(t.vendido)} nota="pelo preço de venda" /><Dado rotulo="Entrou" valor={dinheiro(t.comprado)} nota="pelo custo" /><Dado rotulo="Perdas e uso" valor={dinheiro(t.saidas)} nota="pelo custo" /><Dado rotulo="Ganho sobre o custo" valor={dinheiro(t.ganho)} nota="vendas menos custo do vendido" /></div>
      {movs.length ? <Barras movs={movs} dias={n} /> : <div className="mb-3 rounded-[26px] border border-linha bg-cd"><Vazio titulo="Nada se moveu no período">Entradas, vendas e retiradas feitas em Produtos aparecem aqui.</Vazio></div>}
      <div className="grid items-start gap-3 lg:grid-cols-2 2xl:grid-cols-3">
        <Tile titulo="Mais vendidos, por classe"><p className="mb-3 text-[12.5px] text-tinta3">A soma 80% da venda, B vai até 95%, C é o resto.</p>{abc.length ? <table className="tb"><tbody>{abc.slice(0, 12).map((p, i) => <tr key={p.nome + i}><td><Marca tom={p.c === 'A' ? 'bom' : p.c === 'B' ? 'medio' : ''}>{p.c}</Marca></td><td>{p.nome}<small>{quanto(p.q, p.un)}</small></td><td className="n">{dinheiro(p.v)}</td></tr>)}</tbody></table> : <p className="text-[13.5px] text-tinta2">Nenhuma venda no período.</p>}</Tile>
        <Tile titulo="Dura quanto tempo"><p className="mb-3 text-[12.5px] text-tinta3">Estoque de hoje dividido pela saída média diária.</p>{duracao.length ? <table className="tb"><tbody>{duracao.slice(0, 12).map(({ p, media, dura }) => <tr key={p.id}><td>{p.nome}<small>há {quanto(p.current_stock, p.unidade)}, saem {numero(media, 1)} por dia</small></td><td className="n"><Marca tom={dura <= 3 ? 'ruim' : dura <= 7 ? 'medio' : 'bom'}>{dura > 365 ? 'mais de 1 ano' : emDias(dura)}</Marca></td></tr>)}</tbody></table> : <p className="text-[13.5px] text-tinta2">Sem saídas para calcular.</p>}</Tile>
        <Tile titulo="Parados no período" className="lg:col-span-2 2xl:col-span-1"><p className="mb-3 text-[12.5px] text-tinta3">Têm estoque e não saíram nenhuma vez. Somam {dinheiro(parados.reduce((a, p) => a + p.current_stock * p.custo, 0))}.</p>{parados.length ? <table className="tb"><tbody>{parados.slice(0, 12).map((p) => <tr key={p.id}><td>{p.nome}<small>{quanto(p.current_stock, p.unidade)}</small></td><td className="n">{dinheiro(p.current_stock * p.custo)}</td></tr>)}</tbody></table> : <p className="text-[13.5px] text-tinta2">Nenhum produto com custo ficou parado.</p>}</Tile>
      </div></div>}
  </>
}
