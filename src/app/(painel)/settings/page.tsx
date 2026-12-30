'use client'
import Link from 'next/link'
import { useEffect, useState } from 'react'
import { Abas, Campo, Num, Topo, useDados, useGravar } from '@/components/ui'
import { useTema } from '@/components/painel/casca'
import { TELAS } from '@/components/painel/menu'
import { useEu } from '@/lib/sessao'
import { supabase } from '@/lib/supabase'

const Linha = ({ titulo, texto, children }: { titulo: string; texto: string; children: React.ReactNode }) => <div className="flex flex-wrap items-center justify-between gap-x-6 gap-y-3 border-t border-linha py-4 first:border-0"><div className="min-w-0"><p className="text-[14.5px] font-medium">{titulo}</p><p className="mt-0.5 max-w-[52ch] text-[13px] text-tinta2">{texto}</p></div>{children}</div>

export default function Ajustes() {
  const { eu, pode, ajustes, setAjustes } = useEu(), { tema, trocar } = useTema(), { gravar, ocupado } = useGravar(), dono = pode('settings_manage')
  const [a, setA] = useState<{ nome: string; telefone: string; meta: number | null; margem: number | null; parado: number | null; cobertura: number | null }>(ajustes), [vista, setVista] = useState('lista'), [lat, setLat] = useState('solta'), [inicio, setInicio] = useState('/dashboard')
  useEffect(() => { setVista(localStorage.getItem('estoque-vista') || 'lista'); setLat(localStorage.getItem('lateral') || 'solta') }, [])
  useDados(async () => { const { data } = await supabase.from('app_settings').select('settings').eq('section', 'painel').maybeSingle(); if (data?.settings?.inicio) setInicio(data.settings.inicio); return true })
  const telas = TELAS.filter((t) => !t.perm || pode(t.perm))
  const salvar = async (e: React.FormEvent) => {
    e.preventDefault()
    const n = { nome: a.nome.trim(), telefone: a.telefone.trim(), meta: a.meta || 0, margem: Math.min(95, Math.max(1, a.margem || 65)), parado: Math.min(365, Math.max(7, Math.round(a.parado || 60))), cobertura: Math.min(60, Math.max(1, Math.round(a.cobertura || 7))) }
    if (await gravar(() => supabase.from('ajustes').update({ dados: n, updated_at: new Date().toISOString(), updated_by: eu.id }).eq('id', true).select('id').single(), 'Ajustes salvos para todos.')) { setAjustes(n); setA(n) }
  }
  return <>
    <Topo titulo="Ajustes" texto="Os do estabelecimento valem para todos. Os seus, só para você." />
    <div className="bento grid items-start gap-3 xl:grid-cols-2">
      <section className="rounded-[26px] border border-linha bg-cd p-5"><h2 className="mb-1 text-[16px] font-semibold">Estabelecimento</h2><p className="mb-5 text-[13px] text-tinta2">{dono ? 'Entram nos relatórios, na lista de compras, nos alertas e no financeiro.' : 'Só quem cuida do sistema muda estes campos.'}</p>
        <form onSubmit={salvar} className="grid gap-4"><fieldset disabled={!dono || ocupado} className="grid gap-4"><div className="fl"><Campo rotulo="Nome"><input maxLength={80} value={a.nome} onChange={(e) => setA({ ...a, nome: e.target.value })} placeholder="Como aparece nos relatórios" /></Campo><Campo rotulo="Telefone"><input type="tel" maxLength={30} value={a.telefone} onChange={(e) => setA({ ...a, telefone: e.target.value })} /></Campo></div><div className="fl"><Campo rotulo="Meta do mês (R$)" dica="Zero desliga a meta."><Num valor={a.meta} mudar={(v) => setA({ ...a, meta: v })} /></Campo><Campo rotulo="Sobra desejada por prato (%)" dica="Sugere o preço no cardápio."><Num valor={a.margem} mudar={(v) => setA({ ...a, margem: v })} /></Campo></div><div className="fl"><Campo rotulo="Parado depois de (dias)" dica="Sem nenhuma saída nesse tempo."><Num valor={a.parado} mudar={(v) => setA({ ...a, parado: v })} /></Campo><Campo rotulo="Comprar para (dias)" dica="Período inicial da lista."><Num valor={a.cobertura} mudar={(v) => setA({ ...a, cobertura: v })} /></Campo></div></fieldset>{dono && <button className="bt cheio justify-self-start" disabled={ocupado}>Salvar para todos</button>}</form></section>
      <section className="rounded-[26px] border border-linha bg-cd p-5"><h2 className="mb-3 text-[16px] font-semibold">Seu painel</h2>
        <Linha titulo="Tema" texto="Fica guardado neste navegador."><Abas nome="Tema" valor={tema} mudar={(v) => v !== tema && trocar()} opcoes={[['dark', 'Escuro'], ['light', 'Claro']]} /></Linha>
        <Linha titulo="Menu lateral" texto="Solto, abre quando o mouse passa por cima. Fixo, fica sempre aberto. O atalho é ⌘B."><Abas nome="Menu lateral" valor={lat} mudar={(v) => { setLat(v); localStorage.setItem('lateral', v); dispatchEvent(new Event('lateral')) }} opcoes={[['solta', 'Solto'], ['fixa', 'Fixo']]} /></Linha>
        <Linha titulo="Produtos" texto="Lista cabe mais; cartões mostram a barra de quantidade."><Abas nome="Produtos" valor={vista} mudar={(v) => { setVista(v); localStorage.setItem('estoque-vista', v) }} opcoes={[['lista', 'Lista'], ['cartoes', 'Cartões']]} /></Linha>
        <Linha titulo="Primeira tela" texto="A que abre depois do login, em qualquer aparelho."><Campo rotulo=" "><select aria-label="Primeira tela" value={inicio} disabled={ocupado} onChange={async (e) => { const v = e.target.value; if (await gravar(() => supabase.from('app_settings').upsert({ user_id: eu.id, section: 'painel', settings: { inicio: v }, updated_at: new Date().toISOString() }, { onConflict: 'user_id,section' }), 'Primeira tela trocada.')) setInicio(v) }}>{telas.map((t) => <option key={t.href} value={t.href}>{t.nome}</option>)}</select></Campo></Linha>
        <Linha titulo="Conta e senha" texto="Nome, foto, senha e as outras sessões abertas."><Link href="/profile" className="bt p">Abrir o perfil</Link></Linha></section>
    </div>
  </>
}
