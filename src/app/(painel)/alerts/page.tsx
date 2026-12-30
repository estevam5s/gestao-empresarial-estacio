'use client'
import Link from 'next/link'
import { useState } from 'react'
import { ArrowUpRight, Plus } from 'lucide-react'
import { Campo, Certeza, Dado, Falha, Janela, Lendo, Marca, Pe, Topo, useDados, useGravar, Vazio } from '@/components/ui'
import { useEu } from '@/lib/sessao'
import { useEstoque } from '@/lib/estoque'
import { supabase, todas } from '@/lib/supabase'
import { atras, chaveDia, diaHora, dinheiro, numero, quanto } from '@/lib/formato'

type Aviso = { tom: 'ruim' | 'medio' | ''; titulo: string; texto: string; itens: string[]; href: string; chamada: string }
const TOM: Record<string, ['ruim' | 'medio' | 'bom' | '', string]> = { critical: ['ruim', 'Urgente'], warning: ['medio', 'Atenção'], info: ['', 'Lembrete'], success: ['bom', 'Feito'] }

/** Avisos calculados na hora com o que há no banco, e lembretes escritos pela equipe. */
export default function Alertas() {
  const { eu, pode, ajustes } = useEu(), { produtos, repor, lendo, erro, reler } = useEstoque(), { gravar, ocupado, erro: falhou, setErro } = useGravar(), gestao = pode('financial_view')
  const [f, setF] = useState<{ title: string; description: string; type: string } | null>(null), [feitos, setFeitos] = useState(false)
  const t = useDados(async () => {
    const [saidas, pratos, caixa, pagar, notas] = await Promise.all([
      todas<any>(() => supabase.from('movements').select('product_id').neq('type', 'in').gte('created_at', atras(ajustes.parado)).order('id')),
      supabase.from('menu_items').select('id, nome, menu_item_ingredientes(quantidade, produtos(nome, current_stock))').eq('ativo', true).eq('disponivel', true),
      gestao ? todas<any>(() => supabase.from('financial_data').select('full_day').order('id')) : [],
      gestao ? todas<any>(() => supabase.from('daily_payments').select('final_amount, payment_date').eq('payment_status', 'pendente').order('id')) : [],
      supabase.from('system_alerts').select('*').eq('auto_generated', false).order('created_at', { ascending: false }).limit(200),
    ])
    if (pratos.error) throw pratos.error; if (notas.error) throw notas.error
    return { saiu: new Set(saidas.map((x) => x.product_id)), pratos: pratos.data as any[], caixa: caixa.map((x: any) => x.full_day.split('/').reverse().join('-')).sort().pop() as string | undefined, pagar, notas: notas.data as any[] }
  }, [gestao, ajustes.parado])
  if (lendo || (t.lendo && !t.d)) return <Lendo linhas={6} />
  if (erro || !t.d) return <Falha texto={erro || t.erro} denovo={() => { reler(); t.reler() }} />
  const { saiu, pratos, caixa, pagar, notas } = t.d
  const zero = repor.filter((p) => p.current_stock <= 0), baixo = repor.filter((p) => p.current_stock > 0), demais = produtos.filter((p) => p.max_stock && p.current_stock > p.max_stock)
  const parado = produtos.filter((p) => p.current_stock > 0 && !saiu.has(p.id) && p.created_at < atras(ajustes.parado)), semCusto = produtos.filter((p) => !p.custo)
  const travados = pratos.filter((p) => p.menu_item_ingredientes.some((i: any) => Number(i.produtos?.current_stock || 0) < Number(i.quantidade)))
  const diasCaixa = caixa ? Math.floor((Date.parse(chaveDia()) - Date.parse(caixa)) / 864e5) : null, antigas = pagar.filter((p: any) => p.payment_date < chaveDia(new Date(Date.now() - 7 * 864e5)))
  const avisos = ([
    zero.length && { tom: 'ruim', titulo: `${zero.length} ${zero.length === 1 ? 'produto acabou' : 'produtos acabaram'}`, texto: 'Não há nada na prateleira.', itens: zero.map((p) => p.nome), href: '/purchases', chamada: 'Pôr na compra' },
    travados.length && { tom: 'ruim', titulo: `${travados.length} ${travados.length === 1 ? 'prato do dia não sai' : 'pratos do dia não saem'}`, texto: 'Falta ingrediente para fazer nem que seja um.', itens: travados.map((p) => p.nome), href: '/menu', chamada: 'Ver o cardápio' },
    baixo.length && { tom: 'medio', titulo: `${baixo.length} no mínimo ou abaixo`, texto: 'Ainda tem, mas chegou na hora de repor.', itens: baixo.map((p) => `${p.nome}, ${quanto(p.current_stock, p.unidade)}`), href: '/purchases', chamada: 'Montar a lista' },
    demais.length && { tom: 'medio', titulo: `${demais.length} acima do máximo`, texto: 'Comprado além do teto que você definiu.', itens: demais.map((p) => `${p.nome}, ${quanto(p.current_stock, p.unidade)}`), href: '/inventory', chamada: 'Ver produtos' },
    parado.length && { tom: 'medio', titulo: `${parado.length} sem sair há ${ajustes.parado} dias`, texto: `Somam ${dinheiro(parado.reduce((a, p) => a + p.current_stock * p.custo, 0))} pelo custo.`, itens: parado.map((p) => p.nome), href: '/reports', chamada: 'Abrir relatórios' },
    diasCaixa !== null && diasCaixa > 2 && { tom: 'medio', titulo: `Caixa sem lançamento há ${numero(diasCaixa)} dias`, texto: `O último dia lançado foi ${caixa!.split('-').reverse().join('/')}.`, itens: [], href: '/financial?novo=1', chamada: 'Lançar o dia' },
    antigas.length && { tom: 'medio', titulo: `${antigas.length} diárias esperando há mais de uma semana`, texto: `Total de ${dinheiro(antigas.reduce((a: number, p: any) => a + Number(p.final_amount), 0))}.`, itens: [], href: '/employees?aba=pagar', chamada: 'Ver pagamentos' },
    semCusto.length && { tom: '', titulo: `${semCusto.length} sem custo informado`, texto: 'Ficam fora do valor parado e do custo dos pratos.', itens: semCusto.map((p) => p.nome), href: '/inventory?situacao=custo', chamada: 'Completar' },
  ].filter(Boolean)) as Aviso[]
  const vistas = notas.filter((n) => n.resolved === feitos)
  return <>
    <Topo titulo="Alertas" texto="O que o sistema achou agora, lendo o estoque, o cardápio e o caixa. Resolveu a causa, o aviso some."><button className="bt cheio" onClick={() => { setErro(''); setF({ title: '', description: '', type: 'info' }) }}><Plus size={16} />Novo lembrete</button></Topo>
    <div className="bento mb-3 grid grid-cols-2 gap-3 lg:grid-cols-4"><Dado rotulo="Urgentes" valor={numero(avisos.filter((a) => a.tom === 'ruim').length)} tom={avisos.some((a) => a.tom === 'ruim') ? 'ruim' : 'bom'} /><Dado rotulo="Para olhar" valor={numero(avisos.filter((a) => a.tom === 'medio').length)} tom={avisos.some((a) => a.tom === 'medio') ? 'medio' : undefined} /><Dado rotulo="Lembretes abertos" valor={numero(notas.filter((n) => !n.resolved).length)} /><Dado rotulo="Para voltar ao mínimo" valor={dinheiro(repor.reduce((a, p) => a + Math.max(0, p.min_stock - p.current_stock) * p.custo, 0))} nota="pelo custo cadastrado" /></div>
    {avisos.length ? <ul className="bento mb-3 grid gap-3 md:grid-cols-2 2xl:grid-cols-3">{avisos.map((a) => <li key={a.titulo} className="flex flex-col rounded-[26px] border border-linha bg-cd p-5"><div className="flex items-start justify-between gap-3"><h2 className="text-[18px] font-semibold leading-snug">{a.titulo}</h2><Marca tom={a.tom}>{a.tom === 'ruim' ? 'Urgente' : a.tom ? 'Atenção' : 'Quando der'}</Marca></div><p className="mt-1.5 text-[13.5px] text-tinta2">{a.texto}</p>{a.itens.length > 0 && <p className="mt-4 flex flex-wrap gap-1.5">{a.itens.slice(0, 6).map((x, i) => <span key={x + i} className="mk">{x}</span>)}{a.itens.length > 6 && <span className="mk">mais {a.itens.length - 6}</span>}</p>}<div className="flex-1" /><Link href={a.href} className="bt p mt-5 self-start">{a.chamada}<ArrowUpRight size={14} /></Link></li>)}</ul> : <div className="mb-3 rounded-[26px] border border-linha bg-cd"><Vazio titulo="Nada fora do lugar">{produtos.length ? 'Os produtos estão acima do mínimo e nada pede atenção.' : 'Os avisos começam quando houver produtos cadastrados.'}</Vazio></div>}
    <section className="rounded-[26px] border border-linha bg-cd p-4 sm:p-5"><div className="mb-3 flex flex-wrap items-center justify-between gap-3"><h2 className="text-[15px] font-semibold">Lembretes da equipe</h2><div className="flex gap-1.5"><button className="bt p" aria-pressed={!feitos} onClick={() => setFeitos(false)}>Abertos</button><button className="bt p" aria-pressed={feitos} onClick={() => setFeitos(true)}>Resolvidos</button></div></div>
      {vistas.length ? <ul>{vistas.map((n) => <li key={n.id} className="flex flex-wrap items-center gap-x-4 gap-y-2 border-t border-linha py-3 text-[14px]"><Marca tom={TOM[n.type]?.[0]}>{TOM[n.type]?.[1]}</Marca><span className="min-w-[180px] flex-1"><b className="font-medium">{n.title}</b><small className="block text-[12.5px] text-tinta2">{n.description}</small><small className="text-[12px] text-tinta3">{n.metadata?.quem ? `${n.metadata.quem}, ` : ''}{diaHora(n.created_at)}{n.resolved_at ? `, resolvido em ${diaHora(n.resolved_at)}` : ''}</small></span><button className="bt p" disabled={ocupado} onClick={async () => { if (await gravar(() => supabase.from('system_alerts').update({ resolved: !n.resolved, resolved_at: n.resolved ? null : new Date().toISOString() }).eq('id', n.id).select('id').single(), n.resolved ? 'Reaberto.' : 'Resolvido.')) t.reler() }}>{n.resolved ? 'Reabrir' : 'Resolvido'}</button>{pode('settings_manage') && <Certeza className="p" rotulo="Excluir" pergunta="Confirmar" aoConfirmar={async () => { if (await gravar(() => supabase.from('system_alerts').delete().eq('id', n.id).select('id').single(), 'Lembrete excluído.')) t.reler() }} />}</li>)}</ul> : <Vazio titulo={feitos ? 'Nada resolvido ainda' : 'Nenhum lembrete aberto'}>{!feitos && 'Use para recados do dia: o freezer que parou, o fornecedor que atrasou.'}</Vazio>}</section>
    {f && <Janela titulo="Novo lembrete" texto="Todos que veem o estoque veem este recado." fechar={() => setF(null)} enviar={async () => { if (await gravar(() => supabase.from('system_alerts').insert({ ...f, title: f.title.trim(), description: f.description.trim() || 'Sem detalhe.', category: 'recado', icon: '', auto_generated: false, metadata: { quem: eu.name } }), 'Lembrete criado.')) { setF(null); setFeitos(false); t.reler() } }}><Campo rotulo="Recado"><input required autoFocus maxLength={120} value={f.title} onChange={(e) => setF({ ...f, title: e.target.value })} /></Campo><Campo rotulo="Detalhe"><textarea rows={3} maxLength={600} value={f.description} onChange={(e) => setF({ ...f, description: e.target.value })} /></Campo><Campo rotulo="Importância"><select value={f.type} onChange={(e) => setF({ ...f, type: e.target.value })}><option value="info">Lembrete</option><option value="warning">Atenção</option><option value="critical">Urgente</option></select></Campo>{falhou && <p className="erro" role="alert">{falhou}</p>}<Pe><button type="button" className="bt" onClick={() => setF(null)}>Cancelar</button><button className="bt cheio" disabled={ocupado}>Criar</button></Pe></Janela>}
  </>
}
