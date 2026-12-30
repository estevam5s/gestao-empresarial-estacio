'use client'
import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react'
import { supabase } from './supabase'
import type { Papel, Permissao, Pessoa } from './papeis'

/** Chama as rotas do servidor. O login vai sozinho, no cookie que o navegador não deixa ler. */
export async function servidor<T = any>(caminho: string, metodo = 'GET', corpo?: unknown): Promise<T> {
  const r = await fetch(`/api/${caminho}`, { method: metodo, headers: corpo === undefined ? {} : { 'Content-Type': 'application/json' }, body: corpo === undefined ? undefined : JSON.stringify(corpo) }).catch(() => { throw new Error('Sem conexão. Tente de novo.') })
  const d = await r.json().catch(() => ({}))
  if (!r.ok) { if (r.status === 401 && !['entrar', 'eu', 'senha'].includes(caminho)) dispatchEvent(new Event('sessao-caiu')); throw Object.assign(new Error(d.erro || 'Não deu certo agora. Tente de novo.'), { status: r.status }) }
  return d as T
}
export const entrar = (usuario: string, senha: string): Promise<string | null> => servidor('entrar', 'POST', { usuario, senha }).then(() => null, (e) => e.message)
export const temSessao = () => servidor('eu').then(() => true, () => false)

/** Ajustes do estabelecimento, iguais para todos. */
export type Ajustes = { nome?: string; telefone?: string; meta?: number; margem?: number; parado?: number; cobertura?: number }
export const PADRAO = { nome: '', telefone: '', meta: 0, margem: 65, parado: 60, cobertura: 7 }
type Ctx = { eu: Pessoa | null; estado: 'lendo' | 'pronta' | 'fora' | 'falha'; pode: (p: Permissao) => boolean; mudar: (d: Partial<Pessoa>) => void; sair: () => Promise<void>; ajustes: typeof PADRAO; setAjustes: (a: typeof PADRAO) => void }
const Contexto = createContext<Ctx | null>(null)
export const useSessao = () => { const c = useContext(Contexto); if (!c) throw new Error('sem sessão'); return c }
/** Dentro do painel a pessoa sempre existe: a casca só desenha as telas depois de ler o perfil. */
export const useEu = () => { const s = useSessao(); return { ...s, eu: s.eu! } }

export function Sessao({ children }: { children: ReactNode }) {
  const [eu, setEu] = useState<Pessoa | null>(null), [estado, setEstado] = useState<Ctx['estado']>('lendo'), [perms, setPerms] = useState<Set<string>>(new Set()), [ajustes, setAjustes] = useState(PADRAO)
  useEffect(() => {
    let vivo = true
    const caiu = () => { setEu(null); setEstado('fora') }
    addEventListener('sessao-caiu', caiu)
    ;(async () => {
      try {
        const p = await servidor<Pessoa>('eu')
        const [r, a] = await Promise.all([supabase.from('role_permissions').select('permission_id').eq('role_id', p.role as Papel).eq('granted', true), supabase.from('ajustes').select('dados').maybeSingle()])
        if (r.error) throw r.error
        if (vivo) { setPerms(new Set(r.data.map((x: any) => x.permission_id))); setAjustes({ ...PADRAO, ...(a.data?.dados || {}) }); setEu(p); setEstado('pronta') }
      } catch (e: any) { if (vivo) setEstado(e?.status === 401 ? 'fora' : 'falha') }
    })()
    return () => { vivo = false; removeEventListener('sessao-caiu', caiu) }
  }, [])
  const sair = useCallback(async () => { await servidor('sair', 'POST', {}).catch(() => {}); setEu(null); setEstado('fora') }, [])
  const v = useMemo<Ctx>(() => ({ eu, estado, sair, ajustes, setAjustes, pode: (p) => !!eu && (eu.role === 'admin' || perms.has(p)), mudar: (d) => setEu((x) => (x ? { ...x, ...d } : x)) }), [eu, estado, sair, perms, ajustes])
  return <Contexto.Provider value={v}>{children}</Contexto.Provider>
}
