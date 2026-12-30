'use client'
import { Fragment, useState } from 'react'
import { Lock } from 'lucide-react'
import { Falha, Lendo, Topo, useDados, useGravar } from '@/components/ui'
import { useEu } from '@/lib/sessao'
import { supabase } from '@/lib/supabase'
import { PAPEIS, PERMISSOES, type Papel } from '@/lib/papeis'

/** Quem confere é o banco, em cada leitura e gravação. Aqui só se escolhe. */
export default function Permissoes() {
  const { eu } = useEu(), { gravar } = useGravar(), [indo, setIndo] = useState(''), pode = eu.role === 'admin'
  const { d, erro, lendo, reler, setD } = useDados(async () => {
    const [p, c] = await Promise.all([supabase.from('role_permissions').select('role_id, permission_id, granted'), supabase.from('admin_users').select('role, is_active')])
    if (p.error) throw p.error
    return { mapa: Object.fromEntries((p.data as any[]).map((x) => [`${x.role_id}.${x.permission_id}`, x.granted])) as Record<string, boolean>, contas: (c.data || []) as { role: Papel; is_active: boolean }[] }
  })
  if (!d) return lendo ? <Lendo linhas={8} /> : <Falha texto={erro} denovo={reler} />
  const trocar = async (papel: Papel, perm: string) => {
    const k = `${papel}.${perm}`, novo = !d.mapa[k]; setIndo(k)
    if (await gravar(() => supabase.from('role_permissions').update({ granted: novo }).eq('role_id', papel).eq('permission_id', perm).select('role_id').single(), novo ? 'Liberado.' : 'Tirado.')) setD({ ...d, mapa: { ...d.mapa, [k]: novo } })
    setIndo('')
  }
  return <>
    <Topo titulo="Permissões" texto={pode ? 'O que cada papel pode fazer. A mudança vale no próximo clique de quem está usando.' : 'O que cada papel pode fazer. Só administrador muda.'} />
    {erro && <Falha texto={erro} denovo={reler} />}
    <section className="rounded-[26px] border border-linha bg-cd p-4 sm:p-5"><div className="rola"><table className="tb min-w-[640px]"><thead><tr><th>Permissão</th>{PAPEIS.map((p) => { const n = d.contas.filter((c) => c.role === p.id && c.is_active).length; return <th key={p.id} className="!text-center">{p.nome}<small className="!mt-0 font-normal">{n} {n === 1 ? 'conta' : 'contas'}</small></th> })}</tr></thead><tbody>{PERMISSOES.map((g) => <Fragment key={g.grupo}><tr className="hover:!bg-transparent"><td colSpan={5} className="!border-0 !pb-1 !pt-6 text-[12.5px] text-tinta3">{g.grupo}</td></tr>{g.itens.map(([id, nome, texto]) => <tr key={id}><td><b className="font-medium">{nome}</b><small>{texto}</small></td>{PAPEIS.map((p) => { const k = `${p.id}.${id}`, sim = p.id === 'admin' || !!d.mapa[k]; return <td key={p.id} className="!text-center">{p.id === 'admin' ? <span className="inline-grid size-9 place-items-center text-tinta3" title="O administrador pode tudo"><Lock size={15} /><span className="sr-only">Sempre liberado</span></span> : <button type="button" role="switch" aria-checked={sim} aria-label={`${nome} para ${p.nome}`} disabled={!pode || indo === k} onClick={() => trocar(p.id, id)} className="chave" />}</td> })}</tr>)}</Fragment>)}</tbody></table></div></section>
    <p className="mt-4 max-w-[70ch] text-[13px] text-tinta2">Uma conta com a tela fechada também não lê os dados por fora: cada tabela confere a permissão antes de responder.</p>
  </>
}
