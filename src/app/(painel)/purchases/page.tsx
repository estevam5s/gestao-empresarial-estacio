'use client'
import { useEffect, useMemo, useState } from 'react'
import { Copy, FileSpreadsheet, PackageCheck, Printer, Send } from 'lucide-react'
import { Abas, Campo, Dado, Falha, Janela, Lendo, Marca, Num, Pe, Topo, useAviso, useDados, useGravar, Vazio } from '@/components/ui'
import { useEu } from '@/lib/sessao'
import { mover, precisaRepor, situacao, useEstoque, type Produto } from '@/lib/estoque'
import { supabase, todas } from '@/lib/supabase'
import { atras, dinheiro, motivo, numero, planilha, quanto, emDias } from '@/lib/formato'

const INTEIRAS = ['unidade', 'pacote', 'caixa', 'fardo', 'duzia']
/** O que falta para ficar com o mínimo mais a saída média dos dias escolhidos. */
function sugerir(p: Produto, media: number, dias: number) {
  const falta = Math.max(0, p.min_stock + media * dias - p.current_stock)
  return INTEIRAS.includes(p.unidade) ? Math.ceil(falta - 1e-9) : Math.ceil(falta * 10 - 1e-9) / 10
}
export default function Compras() {
  const { pode, ajustes } = useEu(), edita = pode('inventory_edit'), { produtos, lendo, erro, reler } = useEstoque(), avisar = useAviso(), { gravar, ocupado } = useGravar()
  const [dias, setDias] = useState<'7' | '14' | '30'>(ajustes.cobertura <= 7 ? '7' : ajustes.cobertura <= 14 ? '14' : '30'), [mud, setMud] = useState<Record<string, number | null>>({}), [fora, setFora] = useState<string[]>([]), [mais, setMais] = useState<string[]>([]), [chegou, setChegou] = useState<{ nota: string } | null>(null), [parte, setParte] = useState(0)
  const saida = useDados(async () => { const m: Record<string, number> = {}; (await todas<any>(() => supabase.from('movements').select('product_id, quantity').neq('type', 'in').gte('created_at', atras(30)).order('created_at').order('id'))).forEach((x) => { m[x.product_id] = (m[x.product_id] || 0) + Number(x.quantity) / 30 }); return m })
  useEffect(() => { try { const g = JSON.parse(localStorage.getItem('estoque-compras') || '{}'); setMud(g.mud || {}); setFora(g.fora || []); setMais(g.mais || []) } catch {} }, [])
  const guardar = (a: Partial<{ mud: typeof mud; fora: string[]; mais: string[] }>) => { const n = { mud, fora, mais, ...a }; setMud(n.mud); setFora(n.fora); setMais(n.mais); localStorage.setItem('estoque-compras', JSON.stringify(n)) }
  const linhas = useMemo(() => produtos.map((p) => { const media = saida.d?.[p.id] || 0; return { p, media, dura: media ? p.current_stock / media : null, sug: sugerir(p, media, Number(dias)) } }).filter((x) => mais.includes(x.p.id) || precisaRepor(x.p) || (x.dura !== null && x.dura < Number(dias))).sort((a, b) => (a.p.categorias?.nome || 'zz').localeCompare(b.p.categorias?.nome || 'zz') || a.p.nome.localeCompare(b.p.nome)), [produtos, saida.d, dias, mais])
  const qtd = (x: (typeof linhas)[0]) => mud[x.p.id] !== undefined ? mud[x.p.id] : x.sug || null
  const marcadas = linhas.filter((x) => !fora.includes(x.p.id) && (qtd(x) || 0) > 0), custo = marcadas.reduce((a, x) => a + (qtd(x) || 0) * x.p.custo, 0)
  const texto = () => { const g = new Map<string, string[]>(); marcadas.forEach((x) => { const k = x.p.categorias?.nome || 'Outros'; g.set(k, [...(g.get(k) || []), `- ${x.p.nome}: ${quanto(qtd(x), x.p.unidade)}`]) }); return `Compras${ajustes.nome ? ` de ${ajustes.nome}` : ''}, ${new Date().toLocaleDateString('pt-BR')}\n\n${[...g].map(([k, l]) => `${k}\n${l.join('\n')}`).join('\n\n')}` }
  async function receber() {
    if (!chegou) return
    let feitos = 0
    const ok = await gravar(async () => {
      for (const x of marcadas) { const { error } = await mover(x.p.id, 'in', qtd(x)!, chegou.nota.trim() || 'Compra recebida'); if (error) throw new Error(`${x.p.nome}: ${motivo(error)} As ${feitos} entradas anteriores ficaram registradas.`); feitos++; setParte(feitos) }
    }, `${marcadas.length} ${marcadas.length === 1 ? 'entrada registrada' : 'entradas registradas'}.`)
    setParte(0); const mudou = { ...mud }; marcadas.slice(0, feitos).forEach((x) => delete mudou[x.p.id])
    guardar({ mud: mudou, mais: mais.filter((id) => !marcadas.slice(0, feitos).some((x) => x.p.id === id)) })
    if (ok) setChegou(null)
    reler()
  }
  if (lendo || (saida.lendo && !saida.d)) return <Lendo />
  const resto = produtos.filter((p) => !linhas.some((x) => x.p.id === p.id))
  return <>
    <Topo titulo="Compras" texto="A lista sai do mínimo de cada produto e do que saiu nos últimos 30 dias. Ajuste as quantidades antes de comprar."><button className="bt no-print" disabled={!marcadas.length} onClick={() => navigator.clipboard.writeText(texto()).then(() => avisar('Lista copiada.'), () => avisar('O navegador não deixou copiar.', false))}><Copy size={16} />Copiar</button><a className={`bt no-print ${marcadas.length ? '' : 'pointer-events-none opacity-45'}`} href={`https://wa.me/?text=${encodeURIComponent(texto())}`} target="_blank" rel="noopener noreferrer"><Send size={16} />WhatsApp</a><button className="bt no-print" disabled={!marcadas.length} onClick={() => print()}><Printer size={16} />Imprimir</button><button className="bt no-print" disabled={!marcadas.length} onClick={() => planilha('compras', { Compras: marcadas.map((x) => ({ Produto: x.p.nome, Categoria: x.p.categorias?.nome || '', Fornecedor: x.p.suppliers?.name || '', Comprar: qtd(x), Unidade: x.p.unidade, Hoje: x.p.current_stock, 'Custo estimado': Math.round((qtd(x) || 0) * x.p.custo * 100) / 100 })) })}><FileSpreadsheet size={16} />Excel</button>{edita && <button className="bt cheio no-print" disabled={!marcadas.length} onClick={() => setChegou({ nota: '' })}><PackageCheck size={16} />A compra chegou</button>}</Topo>
    {(erro || saida.erro) && <Falha texto={erro || saida.erro} denovo={() => { reler(); saida.reler() }} />}
    <div className="bento mb-3 grid grid-cols-2 gap-3 lg:grid-cols-4"><Dado rotulo="Na lista" valor={numero(marcadas.length)} nota={`de ${linhas.length} sugeridos`} /><Dado rotulo="Custo estimado" valor={dinheiro(custo)} nota="pelo último custo cadastrado" /><Dado rotulo="Acabaram" valor={numero(linhas.filter((x) => x.p.current_stock <= 0).length)} tom={linhas.some((x) => x.p.current_stock <= 0) ? 'ruim' : 'bom'} /><Dado rotulo="Sem custo" valor={numero(marcadas.filter((x) => !x.p.custo).length)} nota="ficam fora da conta" /></div>
    <section className="rounded-[26px] border border-linha bg-cd p-4 sm:p-5">
      <div className="no-print mb-5 flex flex-wrap items-end justify-between gap-3"><div className="grid gap-1.5"><span className="text-[12.5px] text-tinta2">Comprar para quantos dias</span><Abas nome="Dias" valor={dias} mudar={setDias} opcoes={[['7', '1 semana'], ['14', '2 semanas'], ['30', '1 mês']]} /></div><Campo rotulo="Pôr outro produto" className="min-w-[220px]"><select value="" onChange={(e) => e.target.value && guardar({ mais: [...mais, e.target.value], mud: { ...mud, [e.target.value]: 1 } })}><option value="">Escolher</option>{resto.map((p) => <option key={p.id} value={p.id}>{p.nome}</option>)}</select></Campo></div>
      {!linhas.length ? <Vazio titulo="Nada para comprar">Todos os produtos estão acima do mínimo e duram mais que o período escolhido.</Vazio> : <div className="rola"><table className="tb cel"><thead><tr><th>Produto</th><th className="n">Hoje</th><th className="n">Sai por dia</th><th className="n">Dura</th><th>Comprar</th><th className="n">Custo</th></tr></thead><tbody>{linhas.map((x) => { const [tom, t] = situacao(x.p), sim = !fora.includes(x.p.id); return <tr key={x.p.id} style={{ opacity: sim ? 1 : 0.45 }}><td><label className="flex cursor-pointer items-center gap-3"><input type="checkbox" className="size-4 accent-[var(--btn)]" checked={sim} onChange={() => guardar({ fora: sim ? [...fora, x.p.id] : fora.filter((i) => i !== x.p.id) })} aria-label={`Comprar ${x.p.nome}`} /><span><b className="font-medium">{x.p.nome}</b><small>{x.p.categorias?.nome || 'Sem categoria'}{x.p.suppliers?.name ? `, ${x.p.suppliers.name}` : ''}</small></span></label></td><td className="n"><Marca tom={tom}>{x.p.current_stock > 0 ? quanto(x.p.current_stock, x.p.unidade) : t}</Marca></td><td className="n text-tinta2" data-r="sai por dia">{x.media ? numero(x.media, 1) : ''}</td><td className="n text-tinta2" data-r="dura">{x.dura === null ? '' : emDias(x.dura)}</td><td className="toda"><span className="flex items-center gap-2"><Num className="en !min-h-9 !w-24 text-right font-mono" aria-label={`Quantidade de ${x.p.nome}`} valor={qtd(x)} mudar={(v) => guardar({ mud: { ...mud, [x.p.id]: v } })} /><small className="!m-0">{quanto('', x.p.unidade).replace('0 ', '')}</small></span></td><td className="n" data-r="custo">{x.p.custo ? dinheiro((qtd(x) || 0) * x.p.custo) : 'sem custo'}</td></tr> })}</tbody></table></div>}
      {(Object.keys(mud).length > 0 || fora.length > 0 || mais.length > 0) && <button className="bt p no-print mt-4" onClick={() => guardar({ mud: {}, fora: [], mais: [] })}>Voltar para as sugestões</button>}
    </section>
    {chegou && <Janela titulo="A compra chegou" texto={`${marcadas.length} ${marcadas.length === 1 ? 'produto recebe' : 'produtos recebem'} entrada com a quantidade da lista. Confira o que veio antes.`} fechar={() => !ocupado && setChegou(null)} enviar={receber}><ul className="max-h-[280px] overflow-auto text-[13.5px]">{marcadas.map((x) => <li key={x.p.id} className="flex justify-between gap-3 border-t border-linha py-2"><span>{x.p.nome}</span><span className="font-mono">{quanto(qtd(x), x.p.unidade)}</span></li>)}</ul><Campo rotulo="Observação"><input maxLength={200} value={chegou.nota} onChange={(e) => setChegou({ nota: e.target.value })} placeholder="Nota fiscal, fornecedor" /></Campo><Pe><button type="button" className="bt" disabled={ocupado} onClick={() => setChegou(null)}>Cancelar</button><button className="bt cheio" disabled={ocupado}>{ocupado ? `Registrando ${parte} de ${marcadas.length}` : 'Dar entrada em tudo'}</button></Pe></Janela>}
  </>
}
