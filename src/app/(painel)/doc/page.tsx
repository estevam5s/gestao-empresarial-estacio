'use client'
import Link from 'next/link'
import { useState } from 'react'
import { ArrowUpRight } from 'lucide-react'
import { Campo, Topo, Vazio } from '@/components/ui'
import { useEu } from '@/lib/sessao'
import { limpa } from '@/lib/formato'
import { GUIA } from '@/lib/guia'
import { TELAS } from '@/components/painel/menu'

export default function Guia() {
  const { pode } = useEu(), [q, setQ] = useState(''), liberada = (h: string) => { const t = TELAS.find((x) => x.href === h); return !!t && (!t.perm || pode(t.perm)) }
  const l = GUIA.map((g) => ({ ...g, passos: g.passos.filter((p) => !q || limpa(`${g.titulo} ${p[0]} ${p[1]}`).includes(limpa(q.trim()))) })).filter((g) => g.passos.length)
  return <>
    <Topo titulo="Guia de uso" texto="Como fazer cada coisa, na ordem em que aparece no dia." />
    <div className="grid items-start gap-3 xl:grid-cols-[250px_minmax(0,1fr)]">
      <aside className="grid gap-4 rounded-[26px] border border-linha bg-cd p-4 xl:sticky xl:top-0"><Campo rotulo="Procurar no guia"><input type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder="custo, contagem, senha" /></Campo><nav aria-label="Assuntos" className="flex flex-wrap gap-1 xl:grid">{l.map((g) => <a key={g.id} href={`#${g.id}`} className="tk-nav !w-auto">{g.titulo}</a>)}</nav></aside>
      <div className="bento grid gap-3">{l.length ? l.map((g) => <section key={g.id} id={g.id} className="scroll-mt-4 rounded-[26px] border border-linha bg-cd p-5 sm:p-6"><div className="flex flex-wrap items-start justify-between gap-3"><div><h2 className="text-[21px] font-semibold leading-tight">{g.titulo}</h2><p className="mt-1 max-w-[64ch] text-[14px] text-tinta2">{g.texto}</p></div>{g.href && liberada(g.href) && <Link href={g.href} className="bt p">Abrir a tela<ArrowUpRight size={14} /></Link>}</div><dl className="mt-5 grid gap-x-10 gap-y-5 md:grid-cols-2">{g.passos.map(([t, x]) => <div key={t}><dt className="text-[14.5px] font-medium">{t}</dt><dd className="mt-1 text-[13.5px] leading-relaxed text-tinta2">{x}</dd></div>)}</dl></section>) : <div className="rounded-[26px] border border-linha bg-cd"><Vazio titulo="Nada com essa palavra">Tente outra ou pergunte no <Link className="underline" href="/support">Suporte</Link>.</Vazio></div>}</div>
    </div>
  </>
}
