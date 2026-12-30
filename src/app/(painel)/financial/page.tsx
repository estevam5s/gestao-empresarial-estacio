'use client'
import { Suspense, useEffect, useMemo, useState } from 'react'
import { usePathname, useRouter, useSearchParams } from 'next/navigation'
import { FileSpreadsheet, Plus } from 'lucide-react'
import { Bento, Colunas, Linha } from '@/components/painel/bento'
import { Campo, Certeza, Dado, Falha, Janela, Lendo, Num, Pe, Topo, useDados, useGravar, Vazio } from '@/components/ui'
import { useEu } from '@/lib/sessao'
import { supabase, todas } from '@/lib/supabase'
import { chaveDia, dinheiro, numero, planilha, porDia } from '@/lib/formato'

const MESES = ['Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho', 'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro'], SEM = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado']
type Dia = { id: number; full_day: string; total: number; amount: number; iso: string; sem: number }
type Form = { id?: number; rotulo?: string; dia: string; total: number | null; amount: number | null; mexeu: boolean }
const REAL = { t: 'moeda', m: 'brl' } as const

function Financeiro() {
  const q = useSearchParams()!, router = useRouter(), path = usePathname()!, { ajustes } = useEu(), { gravar, ocupado, erro: falhou, setErro } = useGravar()
  const { d, erro, lendo, reler } = useDados(async () => (await todas<any>(() => supabase.from('financial_data').select('*').order('id'))).map((x): Dia => { const iso = x.full_day.split('/').reverse().join('-'); return { ...x, total: Number(x.total), amount: Number(x.amount), iso, sem: new Date(`${iso}T12:00:00`).getDay() } }).sort((a, b) => b.iso.localeCompare(a.iso)))
  const [ano, setAno] = useState(''), [mes, setMes] = useState(''), [mostra, setMostra] = useState(31), [f, setF] = useState<Form | null>(null)
  const abrir = (x?: Dia) => { setErro(''); setF(x ? { id: x.id, rotulo: x.full_day, dia: x.iso, total: x.total, amount: x.amount, mexeu: true } : { dia: chaveDia(), total: null, amount: null, mexeu: false }) }
  useEffect(() => { if (q.get('novo')) { abrir(); router.replace(path) } }, [q]) // eslint-disable-line react-hooks/exhaustive-deps
  const l = useMemo(() => (d || []).filter((x) => (!ano || x.iso.startsWith(ano)) && (!mes || x.iso.slice(5, 7) === mes)), [d, ano, mes])
  const meses = useMemo(() => { const m = new Map<string, number>(); [...l].reverse().forEach((x) => m.set(x.iso.slice(0, 7), (m.get(x.iso.slice(0, 7)) || 0) + x.total)); return [...m].slice(-24).map(([k, valor]) => ({ nome: `${k.slice(5)}/${k.slice(2, 4)}`, valor })) }, [l])
  const semana = SEM.map((nome, i) => { const s = l.filter((x) => x.sem === i); return { nome, valor: s.length ? s.reduce((a, x) => a + x.total, 0) / s.length : 0 } })
  const total = l.reduce((a, x) => a + x.total, 0), melhor = l.reduce<Dia | null>((m, x) => (!m || x.total > m.total ? x : m), null), anos = [...new Set((d || []).map((x) => x.iso.slice(0, 4)))]
  const hoje = chaveDia(), doMes = (d || []).filter((x) => x.iso.startsWith(hoje.slice(0, 7))), feito = doMes.reduce((a, x) => a + x.total, 0), restam = new Date(Number(hoje.slice(0, 4)), Number(hoje.slice(5, 7)), 0).getDate() - Number(hoje.slice(8)) + (doMes.some((x) => x.iso === hoje) ? 0 : 1), pct = ajustes.meta ? Math.min(100, (feito / ajustes.meta) * 100) : 0
  async function salvar() {
    if (!f) return
    const v = { full_day: f.dia.split('-').reverse().join('/'), total: f.total || 0, amount: f.amount || 0 }
    if (!f.id && d?.some((x) => x.iso === f.dia)) return setErro('Este dia já foi lançado. Edite na lista.')
    if (await gravar(() => f.id ? supabase.from('financial_data').update({ total: v.total, amount: v.amount }).eq('id', f.id).select('id').single() : supabase.from('financial_data').insert(v), `${v.full_day} salvo.`)) { setF(null); reler() }
  }
  if (lendo && !d) return <Lendo linhas={7} />
  return <>
    <Topo titulo="Financeiro" texto="Movimento de cada dia e os 10% dos garçons."><button className="bt" disabled={!l.length} onClick={() => planilha('caixa', { Caixa: l.map((x) => ({ Dia: x.full_day, Movimento: x.total, Garçons: x.amount })) })}><FileSpreadsheet size={16} />Excel</button><button className="bt cheio" onClick={() => abrir()}><Plus size={16} />Lançar dia</button></Topo>
    {erro && <Falha texto={erro} denovo={reler} />}
    <div className="fl mb-3 max-w-[420px]"><Campo rotulo="Ano"><select value={ano} onChange={(e) => { setAno(e.target.value); setMostra(31) }}><option value="">Todos</option>{anos.map((a) => <option key={a}>{a}</option>)}</select></Campo><Campo rotulo="Mês"><select value={mes} onChange={(e) => { setMes(e.target.value); setMostra(31) }}><option value="">Todos</option>{MESES.map((n, i) => <option key={n} value={String(i + 1).padStart(2, '0')}>{n}</option>)}</select></Campo></div>
    {ajustes.meta > 0 && <section className="mb-3 rounded-[26px] border border-linha bg-cd p-5"><div className="flex flex-wrap items-end justify-between gap-3"><div><p className="text-[13px] font-medium text-tinta2">Meta de {MESES[Number(hoje.slice(5, 7)) - 1].toLowerCase()}</p><p className="mt-1 font-mono text-[24px] font-semibold tracking-[-.05em]">{dinheiro(feito)} <span className="text-tinta3">de {dinheiro(ajustes.meta)}</span></p></div><p className="text-[13.5px] text-tinta2">{feito >= ajustes.meta ? 'Meta batida.' : restam > 0 ? `Faltam ${dinheiro(ajustes.meta - feito)}: ${dinheiro((ajustes.meta - feito) / restam)} por dia até o fim do mês.` : `Faltaram ${dinheiro(ajustes.meta - feito)}.`}</p></div><span className="mt-4 block h-3 overflow-hidden rounded-full bg-[var(--ln)]"><i className="barra-cresce block h-full rounded-full bg-[var(--btn)]" style={{ width: `${pct}%` }} /></span></section>}
    <Bento>
      <Dado rotulo="Movimento" valor={dinheiro(total)} nota={`${numero(l.length)} ${l.length === 1 ? 'dia lançado' : 'dias lançados'}`} /><Dado rotulo="Média por dia" valor={dinheiro(l.length ? total / l.length : 0)} /><Dado rotulo="Garçons" valor={dinheiro(l.reduce((a, x) => a + x.amount, 0))} nota="soma dos 10%" /><Dado rotulo="Melhor dia" valor={melhor ? dinheiro(melhor.total) : 'sem dado'} nota={melhor && `${melhor.full_day}, ${SEM[melhor.sem]}`} />
      <Linha titulo="Caixa dos últimos dias" dias={porDia(180, (d || []).map((x) => ({ quando: x.iso, v: x.total })))} fmt={REAL} />
      <Colunas titulo="Por mês" itens={meses.length ? meses : [{ nome: 'sem dado', valor: 0 }]} fmt={REAL} className="sm:col-span-2" nota="passe o mouse em um mês" />
      <Colunas titulo="Média por dia da semana" itens={semana} fmt={REAL} className="sm:col-span-2" nota="de domingo a sábado" />
    </Bento>
    <section className="mt-3 rounded-[26px] border border-linha bg-cd p-4 sm:p-5"><h2 className="mb-3 text-[13px] font-medium text-tinta2">Dias</h2>{l.length ? <div className="rola"><table className="tb"><thead><tr><th>Dia</th><th className="n">Movimento</th><th className="n">Garçons</th><th /></tr></thead><tbody>{l.slice(0, mostra).map((x) => <tr key={x.id}><td>{x.full_day}<small>{SEM[x.sem]}</small></td><td className="n">{dinheiro(x.total)}</td><td className="n text-tinta2">{dinheiro(x.amount)}</td><td className="n"><button className="bt p" aria-label={`Editar ${x.full_day}`} onClick={() => abrir(x)}>Editar</button></td></tr>)}</tbody></table></div> : <Vazio titulo={d?.length ? 'Nada neste período' : 'Nenhum dia lançado'} />}{l.length > mostra && <button className="bt mt-4" onClick={() => setMostra((x) => x + 60)}>Mostrar mais</button>}</section>
    {f && <Janela titulo={f.id ? `Dia ${f.rotulo}` : 'Lançar dia'} texto="Ao salvar, o sistema calcula o pagamento de cada funcionário ativo naquele dia. O que já foi pago não muda." fechar={() => setF(null)} enviar={salvar}><Campo rotulo="Dia"><input type="date" required max={chaveDia()} disabled={!!f.id} value={f.dia} onChange={(e) => setF({ ...f, dia: e.target.value })} /></Campo><div className="fl"><Campo rotulo="Movimento (R$)"><Num required autoFocus valor={f.total} mudar={(v) => setF({ ...f, total: v, amount: f.mexeu ? f.amount : v === null ? null : Math.round(v * 10) / 100 })} /></Campo><Campo rotulo="Garçons (R$)" dica={f.mexeu ? undefined : '10% do movimento. Dá para mudar.'}><Num required valor={f.amount} mudar={(v) => setF({ ...f, amount: v, mexeu: true })} /></Campo></div>{falhou && <p className="erro" role="alert">{falhou}</p>}
      <Pe>{f.id && <Certeza rotulo="Excluir" pergunta="Confirmar exclusão" aoConfirmar={async () => { if (await gravar(() => supabase.from('financial_data').delete().eq('id', f.id).select('id').single(), `${f.rotulo} excluído, com os pagamentos ainda não feitos.`)) { setF(null); reler() } }} />}<button type="button" className="bt" onClick={() => setF(null)}>Cancelar</button><button className="bt cheio" disabled={ocupado}>Salvar</button></Pe></Janela>}
  </>
}
export default function Pagina() { return <Suspense fallback={<Lendo />}><Financeiro /></Suspense> }
