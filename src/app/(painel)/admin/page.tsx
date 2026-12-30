'use client'
import Link from 'next/link'
import { useEffect, useState } from 'react'
import { Bento, Bloco, Colunas, Linha, Mais, Medidor, Partes, Tile } from '@/components/painel/bento'
import { Dado, Falha, Lendo, Marca, Topo, useDados } from '@/components/ui'
import { supabase, todas } from '@/lib/supabase'
import { atras, diaHora, numero, porDia } from '@/lib/formato'
import { ACOES, detalhe, ONDE, tomAcao } from '@/lib/historico'
import { PAPEIS } from '@/lib/papeis'

export default function VisaoDoSistema() {
  const [ms, setMs] = useState<number | null>(null)
  const { d, erro, lendo, reler } = useDados(async () => {
    const [contas, logs, tam] = await Promise.all([supabase.from('admin_users').select('id, name, email, role, is_active, last_login_at, login_count').order('last_login_at', { ascending: false, nullsFirst: false }), todas<any>(() => supabase.from('logs').select('id, username, action, resource, details, created_at').gte('created_at', atras(181)).order('created_at', { ascending: false }).order('id'), 15), supabase.rpc('get_database_size')])
    if (contas.error) throw contas.error
    return { contas: contas.data as any[], logs, tam: Number(tam.data || 0) }
  })
  useEffect(() => { let vivo = true; const medir = async () => { const t = performance.now(), { error } = await supabase.from('categorias').select('id', { head: true, count: 'exact' }); if (vivo) setMs(error ? -1 : Math.round(performance.now() - t)) }; medir(); const i = setInterval(medir, 30000); return () => { vivo = false; clearInterval(i) } }, [])
  if (!d) return lendo ? <Lendo linhas={7} /> : <Falha texto={erro} denovo={reler} />
  const ativas = d.contas.filter((c) => c.is_active), sete = atras(7), entraram = ativas.filter((c) => c.last_login_at && c.last_login_at >= sete), trinta = d.logs.filter((l) => l.created_at >= atras(30))
  const conta = (f: (l: any) => string) => { const m = new Map<string, number>(); trinta.forEach((l) => m.set(f(l), (m.get(f(l)) || 0) + 1)); return [...m].map(([nome, valor]) => ({ nome, valor })) }
  const horas = Array.from({ length: 24 }, (_, h) => ({ nome: `${h}h`, valor: trinta.filter((l) => new Date(l.created_at).getHours() === h).length })), semUso = ativas.filter((c) => !c.last_login_at || c.last_login_at < atras(60)), admins = ativas.filter((c) => c.role === 'admin')
  return <>
    <Topo titulo="Visão do sistema" texto="Quem usa, o que mudou e como o servidor está respondendo."><Link href="/admin/users" className="bt">Usuários</Link><Link href="/admin/backup" className="bt cheio">Baixar cópia</Link></Topo>
    {erro && <Falha texto={erro} denovo={reler} />}
    <Bento>
      <Dado rotulo="Contas ativas" valor={numero(ativas.length)} nota={`${d.contas.length - ativas.length} desativadas`} /><Dado rotulo="Entraram em 7 dias" valor={numero(entraram.length)} nota={entraram.slice(0, 3).map((c) => c.name?.split(' ')[0]).join(', ')} /><Dado rotulo="Resposta do banco" valor={ms === null ? 'medindo' : ms < 0 ? 'sem resposta' : `${ms} ms`} tom={ms === null ? undefined : ms < 0 ? 'ruim' : ms > 1500 ? 'medio' : 'bom'} nota="daqui até o servidor, a cada 30 s" /><Dado rotulo="Espaço no banco" valor={d.tam > 1048576 ? `${numero(d.tam / 1048576, 1)} MB` : `${Math.round(d.tam / 1024)} KB`} nota="só o estoque" />
      <Linha titulo="Ações registradas" dias={porDia(180, d.logs.map((l) => ({ quando: l.created_at, v: 1 })))} />
      <Partes titulo="O que fizeram em 30 dias" itens={conta((l) => ACOES[l.action] || l.action)} />
      <Medidor titulo="Contas" href="/admin/users" medidas={[{ nome: 'Uso', valor: entraram.length, total: ativas.length, texto: `${entraram.length} de ${ativas.length}`, nota: 'entraram nesta semana' }, ...PAPEIS.map((p) => ({ nome: p.nome, valor: ativas.filter((c) => c.role === p.id).length, total: ativas.length, texto: String(ativas.filter((c) => c.role === p.id).length), nota: p.texto })).slice(0, 2)]} />
      <Colunas titulo="Hora de uso" itens={horas} nota="últimos 30 dias" /><Bloco titulo="Histórico" valor={numero(trinta.length)} texto="ações em 30 dias, com nome e hora" href="/logs" chamada="Abrir o histórico" />
      <Tile titulo="Para conferir" className="sm:col-span-2"><ul className="grid gap-2.5 text-[13.5px]">{admins.length === 1 && <li className="flex gap-3"><Marca tom="medio">Atenção</Marca><span>Só {admins[0].name} é administrador. Se perder a senha, ninguém mais cria outra.</span></li>}{semUso.length > 0 && <li className="flex gap-3"><Marca tom="medio">Atenção</Marca><span>{semUso.length === 1 ? `${semUso[0].name} não entra` : `${semUso.length} contas não entram`} há mais de 60 dias. Desative se a pessoa saiu.</span></li>}{admins.length > 3 && <li className="flex gap-3"><Marca tom="medio">Atenção</Marca><span>{admins.length} administradores. Deixe esse papel só para quem precisa.</span></li>}{admins.length > 1 && admins.length <= 3 && !semUso.length && <li className="text-tinta2">Nada pendente nas contas.</li>}</ul></Tile>
      <Tile titulo="Onde mexeram em 30 dias" className="sm:col-span-2"><ul className="grid gap-2 text-[13px]">{conta((l) => ONDE[l.resource] || l.resource || 'Outros').sort((a, b) => b.valor - a.valor).slice(0, 6).map((x, _, t) => <li key={x.nome} className="grid grid-cols-[130px_1fr_40px] items-center gap-3"><span className="truncate text-tinta2">{x.nome}</span><span className="h-2 rounded-full bg-[var(--ln)]"><i className="block h-full rounded-full bg-[var(--c3)]" style={{ width: `${(x.valor / t[0].valor) * 100}%` }} /></span><span className="text-right font-mono">{x.valor}</span></li>)}</ul></Tile>
      <Tile titulo="Últimas ações" acao={<Mais href="/logs" />} className="sm:col-span-2 lg:col-span-4"><ul className="grid gap-x-8 lg:grid-cols-2">{d.logs.slice(0, 10).map((l) => <li key={l.id} className="flex items-center gap-3 border-t border-linha py-2.5 text-[13.5px]"><Marca tom={tomAcao(l.action)}>{ACOES[l.action] || l.action}</Marca><span className="min-w-0 flex-1 truncate">{l.username}<span className="text-tinta3"> {ONDE[l.resource] || l.resource} {detalhe(l)}</span></span><small className="shrink-0 text-tinta3">{diaHora(l.created_at)}</small></li>)}</ul></Tile>
    </Bento>
  </>
}
