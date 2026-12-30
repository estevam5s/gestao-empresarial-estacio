'use client'
import { useEffect, type ReactNode } from 'react'
import Link from 'next/link'
import { usePathname, useRouter } from 'next/navigation'
import { Avisos } from '@/components/ui'
import { Simbolo } from '@/components/marca'
import { Sessao, useSessao } from '@/lib/sessao'
import { Estoque } from '@/lib/estoque'
import { nomePapel } from '@/lib/papeis'
import Casca from './casca'
import { telaDe } from './menu'

function Porta({ children }: { children: ReactNode }) {
  const { estado, eu, pode } = useSessao(), path = usePathname()!, router = useRouter()
  useEffect(() => { if (estado === 'fora') router.replace(`/login${path === '/dashboard' ? '' : `?volta=${encodeURIComponent(path + location.search)}`}`) }, [estado, path, router])
  if (estado !== 'pronta' || !eu) return <div className="grid min-h-[100dvh] place-items-center bg-[var(--bg)] text-tinta2"><div className="grid justify-items-center gap-4 text-center"><Simbolo size={52} cor="var(--tx)" caixa="var(--ac)" className={estado === 'falha' ? '' : 'est-pulsa'} />{estado === 'falha' ? <><p className="text-[14px]">O servidor não respondeu.</p><button className="bt cheio" onClick={() => location.reload()}>Tentar de novo</button></> : <p className="text-[13.5px]" role="status">Abrindo o estoque</p>}</div></div>
  const perm = telaDe(path)?.perm
  // quem protege os dados é o banco; aqui a tela só explica por que está fechada
  return <Estoque><Casca>{perm && !pode(perm) ? <div className="mx-auto grid max-w-[460px] justify-items-center gap-4 py-24 text-center"><h1 className="text-[26px] font-semibold">Esta tela está fechada para você</h1><p className="text-[14px] text-tinta2">Você entrou como {nomePapel(eu.role)}. Se precisa dela no trabalho, peça ao administrador.</p><Link href="/dashboard" className="bt cheio">Voltar ao início</Link></div> : children}</Casca></Estoque>
}
export default function Porteiro({ children }: { children: ReactNode }) {
  return <Avisos><Sessao><Porta>{children}</Porta></Sessao></Avisos>
}
