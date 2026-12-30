'use client'
import { useCallback, useEffect, useRef, useState } from 'react'
import { FileSpreadsheet } from 'lucide-react'
import { Campo, Falha, Lendo, Marca, Topo, Vazio } from '@/components/ui'
import { supabase } from '@/lib/supabase'
import { diaHora, motivo, planilha } from '@/lib/formato'
import { ACOES, detalhe, ONDE, tomAcao } from '@/lib/historico'

const ZERO = { acao: '', onde: '', quem: '', desde: '', ate: '' }
export default function Historico() {
  const [f, setF] = useState(ZERO), [l, setL] = useState<any[]>([]), [tem, setTem] = useState(false), [lendo, setLendo] = useState(true), [erro, setErro] = useState(''), vez = useRef(0)
  const ler = useCallback(async (filtro: typeof ZERO, de: number) => {
    const eu = ++vez.current; setLendo(true)
    let q = supabase.from('logs').select('*').order('created_at', { ascending: false }).order('id').range(de, de + 49)
    if (filtro.acao) q = q.eq('action', filtro.acao); if (filtro.onde) q = q.eq('resource', filtro.onde); if (filtro.quem) q = q.ilike('username', `%${filtro.quem.replace(/[%_\\]/g, '')}%`)
    if (filtro.desde) q = q.gte('created_at', new Date(`${filtro.desde}T00:00:00`).toISOString()); if (filtro.ate) q = q.lte('created_at', new Date(`${filtro.ate}T23:59:59`).toISOString())
    const { data, error } = await q
    if (eu !== vez.current) return
    setErro(error ? motivo(error) : ''); setL((a) => (de ? [...a, ...(data || [])] : data || [])); setTem((data || []).length === 50); setLendo(false)
  }, [])
  useEffect(() => { const t = setTimeout(() => ler(f, 0), 250); return () => clearTimeout(t) }, [f, ler])
  const m = (k: keyof typeof ZERO) => (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement>) => setF((x) => ({ ...x, [k]: e.target.value }))
  return <>
    <Topo titulo="Histórico" texto="Quem criou, alterou, excluiu ou entrou no sistema. O registro é feito pelo banco e ninguém apaga."><button className="bt" disabled={!l.length} onClick={() => planilha('historico', { Histórico: l.map((x) => ({ Quando: diaHora(x.created_at), Quem: x.username, 'O que': ACOES[x.action] || x.action, Onde: ONDE[x.resource] || x.resource, Detalhe: detalhe(x) })) })}><FileSpreadsheet size={16} />Excel</button></Topo>
    {erro && <Falha texto={erro} denovo={() => ler(f, 0)} />}
    <section className="rounded-[26px] border border-linha bg-cd p-4 sm:p-5"><div className="fl mb-5"><Campo rotulo="O que"><select value={f.acao} onChange={m('acao')}><option value="">Tudo</option>{Object.entries(ACOES).map(([k, n]) => <option key={k} value={k}>{n}</option>)}</select></Campo><Campo rotulo="Onde"><select value={f.onde} onChange={m('onde')}><option value="">Tudo</option>{Object.entries(ONDE).map(([k, n]) => <option key={k} value={k}>{n === 'Usuários' && k === 'usuarios' ? 'Contas e senhas' : n}</option>)}</select></Campo><Campo rotulo="Pessoa"><input type="search" value={f.quem} onChange={m('quem')} /></Campo><Campo rotulo="Desde"><input type="date" value={f.desde} onChange={m('desde')} /></Campo><Campo rotulo="Até"><input type="date" value={f.ate} onChange={m('ate')} /></Campo></div>
      {lendo && !l.length ? <Lendo /> : !l.length ? <Vazio titulo="Nada encontrado com esses filtros"><button className="bt" onClick={() => setF(ZERO)}>Limpar os filtros</button></Vazio> : <div className={`rola ${lendo ? 'opacity-50' : ''}`}><table className="tb cel"><thead><tr><th>O que</th><th>Onde</th><th>Detalhe</th><th>Quem</th><th>Quando</th></tr></thead><tbody>{l.map((x) => <tr key={x.id}><td><Marca tom={tomAcao(x.action)}>{ACOES[x.action] || x.action}</Marca></td><td>{ONDE[x.resource] || x.resource}</td><td className="toda min-w-[220px] text-tinta2 [overflow-wrap:anywhere]">{detalhe(x)}</td><td>{x.username}</td><td className="whitespace-nowrap font-mono text-[12.5px] text-tinta3">{diaHora(x.created_at)}</td></tr>)}</tbody></table></div>}
      {tem && <button className="bt mt-4" disabled={lendo} onClick={() => ler(f, l.length)}>Mostrar mais</button>}</section>
  </>
}
