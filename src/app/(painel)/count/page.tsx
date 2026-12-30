'use client'
import { useEffect, useMemo, useState } from 'react'
import { Check, Printer } from 'lucide-react'
import { Campo, Certeza, Dado, Falha, Janela, Lendo, Marca, Num, Pe, Topo, useGravar, Vazio } from '@/components/ui'
import { mover, useEstoque, type Produto } from '@/lib/estoque'
import { chaveDia, br, dinheiro, limpa, motivo, numero, quanto } from '@/lib/formato'

const CHAVE = 'estoque-contagem'
type Rasc = Record<string, { v: number; antes: number }>
/** Contagem física: digita o que há na prateleira e o sistema lança só a diferença. O rascunho fica neste aparelho. */
export default function Contagem() {
  const { produtos, categorias, lendo, erro, reler } = useEstoque(), { gravar, ocupado } = useGravar()
  const [r, setR] = useState<Rasc>({}), [busca, setBusca] = useState(''), [cat, setCat] = useState(''), [so, setSo] = useState(false), [fechar, setFechar] = useState(false), [parte, setParte] = useState(0)
  useEffect(() => { try { setR(JSON.parse(localStorage.getItem(CHAVE) || '{}')) } catch {} }, [])
  const guardar = (n: Rasc) => { setR(n); localStorage.setItem(CHAVE, JSON.stringify(n)) }
  const contar = (p: Produto, v: number | null) => { const n = { ...r }; if (v === null) delete n[p.id]; else n[p.id] = { v, antes: n[p.id]?.antes ?? p.current_stock }; guardar(n) }
  const lista = useMemo(() => produtos.filter((p) => (!busca || limpa(`${p.nome} ${p.codigo_barras || ''}`).includes(limpa(busca.trim()))) && (!cat || p.categoria_id === cat) && (!so || !(p.id in r))), [produtos, busca, cat, so, r])
  const contados = produtos.filter((p) => p.id in r), dif = (p: Produto) => Math.round((r[p.id].v - p.current_stock) * 1000) / 1000, difs = contados.filter((p) => dif(p) !== 0)
  const falta = difs.filter((p) => dif(p) < 0).reduce((a, p) => a - dif(p) * p.custo, 0), sobra = difs.filter((p) => dif(p) > 0).reduce((a, p) => a + dif(p) * p.custo, 0)
  const mexeu = contados.filter((p) => r[p.id].antes !== p.current_stock)
  async function lancar() {
    const nota = `Contagem de ${br(chaveDia())}`, feitos = new Set<string>()
    const ok = await gravar(async () => { for (const p of difs) { const d = dif(p), { error } = await mover(p.id, d > 0 ? 'in' : 'out', Math.abs(d), nota); if (error) throw new Error(`${p.nome}: ${motivo(error)} Os anteriores já foram acertados.`); feitos.add(p.id); setParte(feitos.size) } }, difs.length ? `Contagem fechada, com ${difs.length} ${difs.length === 1 ? 'acerto' : 'acertos'}.` : 'Contagem fechada. Tudo bateu.')
    setParte(0); if (ok) { guardar({}); setFechar(false) } else guardar(Object.fromEntries(Object.entries(r).filter(([k]) => !feitos.has(k))))
    reler()
  }
  if (lendo) return <Lendo />
  return <>
    <Topo titulo="Contagem" texto="Conte a prateleira e digite o que achou. Ao fechar, só a diferença vira movimentação. Dá para parar e continuar depois neste aparelho."><button className="bt no-print" onClick={() => print()}><Printer size={16} />Folha para imprimir</button><button className="bt cheio no-print" disabled={!contados.length} onClick={() => setFechar(true)}><Check size={16} />Fechar contagem</button></Topo>
    {erro && <Falha texto={erro} denovo={reler} />}
    <div className="bento no-print mb-3 grid grid-cols-2 gap-3 lg:grid-cols-4"><Dado rotulo="Contados" valor={`${contados.length} de ${produtos.length}`} nota={<span className="mt-2 block h-1.5 rounded-full bg-[var(--ln)]"><i className="block h-full rounded-full bg-[var(--btn)] transition-[width] duration-500" style={{ width: `${produtos.length ? (contados.length / produtos.length) * 100 : 0}%` }} /></span>} /><Dado rotulo="Com diferença" valor={numero(difs.length)} tom={difs.length ? 'medio' : undefined} /><Dado rotulo="Faltou, pelo custo" valor={dinheiro(falta)} tom={falta ? 'ruim' : undefined} /><Dado rotulo="Sobrou, pelo custo" valor={dinheiro(sobra)} /></div>
    <section className="rounded-[26px] border border-linha bg-cd p-4 sm:p-5">
      <div className="fl no-print mb-5 items-end"><Campo rotulo="Procurar"><input type="search" value={busca} onChange={(e) => setBusca(e.target.value)} placeholder="Nome ou código de barras" /></Campo><Campo rotulo="Categoria"><select value={cat} onChange={(e) => setCat(e.target.value)}><option value="">Todas</option>{categorias.map((c) => <option key={c.id} value={c.id}>{c.nome}</option>)}</select></Campo><label className="flex min-h-[42px] cursor-pointer items-center gap-2.5 text-[13.5px]"><input type="checkbox" className="size-4 accent-[var(--btn)]" checked={so} onChange={(e) => setSo(e.target.checked)} />Só o que falta contar</label></div>
      {!lista.length ? <Vazio titulo={produtos.length ? 'Nada aqui para contar' : 'Nenhum produto cadastrado'} /> : <div className="rola"><table className="tb cel"><thead><tr><th>Produto</th><th className="n">No sistema</th><th>Contado</th><th className="n">Diferença</th></tr></thead><tbody>{lista.map((p) => { const c = p.id in r, d = c ? dif(p) : 0; return <tr key={p.id}><td><b className="font-medium">{p.nome}</b><small>{p.categorias?.nome || 'Sem categoria'}{p.codigo_barras ? `, ${p.codigo_barras}` : ''}</small></td><td className="n text-tinta2" data-r="no sistema">{quanto(p.current_stock, p.unidade)}</td><td><span className="flex items-center gap-2"><Num className="en !min-h-9 !w-28 text-right font-mono" aria-label={`Contado de ${p.nome}`} valor={c ? r[p.id].v : null} mudar={(v) => contar(p, v)} /><button type="button" className="bt p no-print" onClick={() => contar(p, p.current_stock)}>Bateu</button></span></td><td className="n">{c && <Marca tom={d === 0 ? 'bom' : d < 0 ? 'ruim' : 'medio'}>{d === 0 ? 'Bateu' : `${d > 0 ? '+' : ''}${quanto(d, p.unidade)}`}</Marca>}</td></tr> })}</tbody></table></div>}
      {contados.length > 0 && <div className="no-print mt-4"><Certeza className="p" rotulo="Descartar a contagem" pergunta="Confirmar: descartar" aoConfirmar={() => guardar({})} /></div>}
    </section>
    {fechar && <Janela larga titulo="Fechar a contagem" texto={difs.length ? 'Estas diferenças viram movimentações com a nota da contagem de hoje.' : 'O que foi contado bateu com o sistema. Nada será movimentado.'} fechar={() => !ocupado && setFechar(false)} enviar={lancar}>
      {mexeu.length > 0 && <p className="rounded-[16px] bg-[var(--sf)] p-3.5 text-[13.5px] text-[var(--avi)]">O estoque de {mexeu.length === 1 ? mexeu[0].nome : `${mexeu.length} produtos`} mudou depois que você contou. Confira {mexeu.length === 1 ? 'esse item' : 'esses itens'} antes de fechar{mexeu.length > 1 ? `: ${mexeu.slice(0, 6).map((p) => p.nome).join(', ')}` : ''}.</p>}
      <ul className="max-h-[320px] overflow-auto text-[13.5px]">{difs.map((p) => <li key={p.id} className="flex justify-between gap-3 border-t border-linha py-2"><span>{p.nome}<small className="block text-tinta3">de {numero(p.current_stock)} para {numero(r[p.id].v)}</small></span><span className={`font-mono ${dif(p) < 0 ? 'text-ruim' : ''}`}>{dif(p) > 0 ? '+' : ''}{quanto(dif(p), p.unidade)}</span></li>)}</ul>
      <Pe><button type="button" className="bt" disabled={ocupado} onClick={() => setFechar(false)}>Voltar a contar</button><button className="bt cheio" disabled={ocupado}>{ocupado ? `Acertando ${parte} de ${difs.length}` : 'Fechar e acertar'}</button></Pe></Janela>}
  </>
}
