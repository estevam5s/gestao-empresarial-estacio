'use client'
import { Suspense, useState } from 'react'
import { useSearchParams } from 'next/navigation'
import { Mail, MapPin, Pencil, Phone, Plus } from 'lucide-react'
import { Campo, Certeza, Falha, Janela, Lendo, Marca, Pe, Topo, useDados, useGravar, Vazio } from '@/components/ui'
import { useEu } from '@/lib/sessao'
import { supabase, todas } from '@/lib/supabase'
import { limpa } from '@/lib/formato'

const NOVO = { id: '', name: '', category: '', contact: '', phone: '', email: '', address: '', status: 'active' }
function Fornecedores() {
  const { pode } = useEu(), edita = pode('inventory_edit'), q = useSearchParams()!, { gravar, ocupado, erro: falhou, setErro } = useGravar()
  const { d, erro, lendo, reler } = useDados(() => todas<any>(() => supabase.from('suppliers').select('*').order('name').order('id')))
  const [busca, setBusca] = useState(q.get('busca') || ''), [so, setSo] = useState('') , [f, setF] = useState<typeof NOVO | null>(null)
  const l = (d || []).filter((s) => (!busca || limpa(`${s.name} ${s.contact} ${s.category} ${s.phone}`).includes(limpa(busca.trim()))) && (!so || s.status === so))
  const abrir = (s?: any) => { setErro(''); setF(s ? (Object.fromEntries(Object.keys(NOVO).map((k) => [k, s[k] || ''])) as typeof NOVO) : NOVO) }
  const muda = (k: keyof typeof NOVO) => (e: React.ChangeEvent<HTMLInputElement>) => setF((x) => x && { ...x, [k]: e.target.value })
  async function salvar() { if (!f) return; const { id, ...x } = f; if (await gravar(() => id ? supabase.from('suppliers').update(x).eq('id', id).select('id').single() : supabase.from('suppliers').insert(x), `${x.name} salvo.`)) { setF(null); reler() } }
  return <>
    <Topo titulo="Fornecedores" texto="Quem vende para o restaurante e como falar com cada um.">{edita && <button className="bt cheio" onClick={() => abrir()}><Plus size={16} />Novo fornecedor</button>}</Topo>
    {erro && <Falha texto={erro} denovo={reler} />}
    <div className="fl mb-4 max-w-[640px]"><Campo rotulo="Procurar"><input type="search" value={busca} onChange={(e) => setBusca(e.target.value)} placeholder="Nome, contato ou o que vende" /></Campo><Campo rotulo="Situação"><select value={so} onChange={(e) => setSo(e.target.value)}><option value="">Todos</option><option value="active">Compramos hoje</option><option value="inactive">Parados</option></select></Campo></div>
    {lendo && !d ? <Lendo /> : !l.length ? <div className="rounded-[26px] border border-linha bg-cd"><Vazio titulo={d?.length ? 'Nenhum encontrado' : 'Nenhum fornecedor cadastrado'}>{!d?.length && edita && <button className="bt cheio" onClick={() => abrir()}>Cadastrar o primeiro</button>}</Vazio></div>
      : <ul className="bento grid gap-3 sm:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4">{l.map((s) => <li key={s.id} className="flex flex-col rounded-[26px] border border-linha bg-cd p-5"><div className="flex items-start justify-between gap-3"><div className="min-w-0"><h2 className="text-[16px] font-semibold leading-snug">{s.name}</h2><p className="mt-0.5 text-[13px] text-tinta2">{[s.category, s.contact].filter(Boolean).join(', ') || 'sem detalhe'}</p></div>{s.status === 'inactive' ? <Marca tom="ruim">Parado</Marca> : edita && <button className="bt p" aria-label={`Editar ${s.name}`} onClick={() => abrir(s)}><Pencil size={14} /></button>}</div>
        <div className="mt-5 grid flex-1 content-end gap-1.5 text-[13.5px] text-tinta2">{s.phone && <a className="flex items-center gap-2.5 hover:text-tinta" href={`tel:${s.phone.replace(/[^\d+]/g, '')}`}><Phone size={14} />{s.phone}</a>}{s.email && <a className="flex items-center gap-2.5 [overflow-wrap:anywhere] hover:text-tinta" href={`mailto:${s.email}`}><Mail size={14} className="shrink-0" />{s.email}</a>}{s.address && <span className="flex items-center gap-2.5"><MapPin size={14} className="shrink-0" />{s.address}</span>}{!s.phone && !s.email && !s.address && <span className="text-tinta3">Sem contato cadastrado</span>}</div>
        {s.status === 'inactive' && edita && <button className="bt p mt-4 self-start" onClick={() => abrir(s)}>Editar</button>}</li>)}</ul>}
    {f && <Janela titulo={f.id ? 'Editar fornecedor' : 'Novo fornecedor'} fechar={() => setF(null)} enviar={salvar}>
      <Campo rotulo="Nome"><input required autoFocus maxLength={120} value={f.name} onChange={muda('name')} /></Campo><div className="fl"><Campo rotulo="O que vende"><input maxLength={80} value={f.category} onChange={muda('category')} /></Campo><Campo rotulo="Pessoa de contato"><input maxLength={80} value={f.contact} onChange={muda('contact')} /></Campo></div><div className="fl"><Campo rotulo="Telefone"><input type="tel" maxLength={30} value={f.phone} onChange={muda('phone')} /></Campo><Campo rotulo="E-mail"><input type="email" maxLength={120} value={f.email} onChange={muda('email')} /></Campo></div><Campo rotulo="Endereço"><input maxLength={200} value={f.address} onChange={muda('address')} /></Campo>
      <label className="flex cursor-pointer items-center gap-2.5 text-[14px]"><input type="checkbox" className="size-4 accent-[var(--btn)]" checked={f.status === 'active'} onChange={(e) => setF({ ...f, status: e.target.checked ? 'active' : 'inactive' })} />Compramos dele hoje</label>{falhou && <p className="erro" role="alert">{falhou}</p>}
      <Pe>{f.id && pode('financial_view') && <Certeza rotulo="Excluir" pergunta="Confirmar exclusão" aoConfirmar={async () => { if (await gravar(() => supabase.from('suppliers').delete().eq('id', f.id).select('id').single(), `${f.name} excluído.`)) { setF(null); reler() } }} />}<button type="button" className="bt" onClick={() => setF(null)}>Cancelar</button><button className="bt cheio" disabled={ocupado}>Salvar</button></Pe></Janela>}
  </>
}
export default function Pagina() { return <Suspense fallback={<Lendo />}><Fornecedores /></Suspense> }
