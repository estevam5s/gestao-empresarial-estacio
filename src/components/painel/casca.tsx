'use client'
import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react'
import Link from 'next/link'
import { usePathname, useRouter } from 'next/navigation'
import { Bell, Bot, ChefHat, FileText, Globe, LogOut, Maximize2, Menu, Minimize2, Moon, Package, Pin, PinOff, Search, Sun, Truck, User, X } from 'lucide-react'
import { Selo } from '@/components/marca'
import { useEu, useSessao } from '@/lib/sessao'
import { useEstoque } from '@/lib/estoque'
import { supabase } from '@/lib/supabase'
import { limpa, quanto } from '@/lib/formato'
import { nomePapel } from '@/lib/papeis'
import Subir from './subir'
import { MENU, TELAS, telaDe, type Item } from './menu'

type Achado = { nome: string; sub: string; href: string; tipo: 'pagina' | 'produto' | 'prato' | 'fornecedor' }
const ICONE = { pagina: FileText, produto: Package, prato: ChefHat, fornecedor: Truck }

/** ⌘K: acha telas, produtos, pratos e fornecedores. */
function Busca({ fechar, telas }: { fechar: () => void; telas: Item[] }) {
  const router = useRouter(), ref = useRef<HTMLDialogElement>(null), { produtos } = useEstoque()
  const [t, setT] = useState(''), [sel, setSel] = useState(0), [outros, setOutros] = useState<Achado[]>([])
  useEffect(() => {
    ref.current?.showModal(); let vivo = true
    Promise.all([supabase.from('menu_items').select('id, nome').eq('ativo', true).order('nome').limit(500), supabase.from('suppliers').select('id, name, category').order('name').limit(500)]).then(([a, b]) => { if (vivo) setOutros([
      ...(a.data ?? []).map((x: any): Achado => ({ nome: x.nome, sub: 'Prato', href: `/menu?busca=${encodeURIComponent(x.nome)}`, tipo: 'prato' })),
      ...(b.data ?? []).map((x: any): Achado => ({ nome: x.name, sub: x.category || 'Fornecedor', href: `/suppliers?busca=${encodeURIComponent(x.name)}`, tipo: 'fornecedor' }))]) }).catch(() => {})
    return () => { vivo = false }
  }, [])
  const lista = useMemo(() => {
    const tudo: (Achado & { p?: string })[] = [...telas.map((i) => ({ nome: i.nome, sub: 'Tela', href: i.href, tipo: 'pagina' as const, p: i.palavras })), ...produtos.map((p) => ({ nome: p.nome, sub: p.current_stock > 0 ? quanto(p.current_stock, p.unidade) : 'Acabou', href: `/inventory?produto=${p.id}`, tipo: 'produto' as const, p: p.codigo_barras || '' })), ...outros]
    return tudo.filter((x) => !t || limpa(`${x.nome} ${x.sub} ${x.p || ''}`).includes(limpa(t.trim()))).slice(0, 40)
  }, [t, outros, produtos, telas])
  const ir = (h: string) => { fechar(); router.push(h) }
  return (
    <dialog ref={ref} onCancel={(e) => { e.preventDefault(); fechar() }} onPointerDown={(e) => e.target === ref.current && fechar()} aria-label="Busca rápida" className="m-auto mt-[12vh] w-[min(600px,calc(100vw-24px))] rounded-[26px] border border-linha bg-cd p-0 text-tinta shadow-2xl backdrop:bg-black/55">
      <div className="flex items-center gap-2.5 border-b border-linha px-5"><Search size={17} className="text-tinta3" aria-hidden />
        <input value={t} autoFocus onChange={(e) => { setT(e.target.value); setSel(0) }} aria-label="Buscar" placeholder="Produto, prato, fornecedor ou tela" className="h-[54px] min-w-0 flex-1 bg-transparent text-[15px] outline-none"
          onKeyDown={(e) => { if (e.key === 'ArrowDown') { e.preventDefault(); setSel((s) => Math.min(lista.length - 1, s + 1)) } if (e.key === 'ArrowUp') { e.preventDefault(); setSel((s) => Math.max(0, s - 1)) } if (e.key === 'Enter' && lista[sel]) { e.preventDefault(); ir(lista[sel].href) } }} />
      </div>
      <ul className="max-h-[50vh] overflow-y-auto p-2">{lista.map((x, i) => { const I = ICONE[x.tipo]; return <li key={x.href + i}><button type="button" onClick={() => ir(x.href)} onPointerMove={() => setSel(i)} className={`flex w-full items-center gap-3 rounded-[16px] px-3 py-2.5 text-left text-[13.5px] ${i === sel ? 'bg-[var(--sf)]' : ''}`}><I size={15} className="shrink-0 text-tinta3" aria-hidden /><span className="min-w-0 flex-1 truncate font-medium">{x.nome}</span><span className="max-w-[40%] truncate text-[12px] text-tinta3">{x.sub}</span></button></li> })}{!lista.length && <li className="px-3 py-6 text-center text-[13.5px] text-tinta2">Nada com esse nome.</li>}</ul>
    </dialog>
  )
}

/** Lateral em ícones: abre com o mouse ou o teclado, fecha ao sair e fixa no botão (ou ⌘B). */
function useLateral() {
  const [fixa, setFixa] = useState(false), [sobre, setSobre] = useState(false), espera = useRef<ReturnType<typeof setTimeout>>(undefined)
  const daqui = (v: boolean, ms: number) => { clearTimeout(espera.current); espera.current = setTimeout(() => setSobre(v), ms) }
  useEffect(() => { setFixa(localStorage.getItem('lateral') === 'fixa'); const f = () => setFixa(localStorage.getItem('lateral') === 'fixa'); addEventListener('lateral', f); return () => { clearTimeout(espera.current); removeEventListener('lateral', f) } }, [])
  return {
    fixa, aberta: fixa || sobre,
    fixar: (v: boolean) => { setFixa(v); clearTimeout(espera.current); setSobre(false); localStorage.setItem('lateral', v ? 'fixa' : 'solta') },
    eventos: {
      onPointerEnter: (e: React.PointerEvent) => { if (e.pointerType !== 'touch') daqui(true, 70) },
      onPointerLeave: (e: React.PointerEvent) => { if (e.pointerType !== 'touch') daqui(false, 160) },
      onFocus: (e: React.FocusEvent) => { if ((e.target as HTMLElement).matches(':focus-visible')) daqui(true, 0) },
      onBlur: (e: React.FocusEvent) => { if (!e.currentTarget.contains(e.relatedTarget as Node | null)) daqui(false, 60) },
      onKeyDown: (e: React.KeyboardEvent) => { if (e.key === 'Escape') daqui(false, 0) },
    },
  }
}
export function useTema() {
  const [tema, setTema] = useState<'dark' | 'light'>('dark')
  useEffect(() => { const f = () => setTema(document.documentElement.dataset.theme === 'light' ? 'light' : 'dark'); f(); const o = new MutationObserver(f); o.observe(document.documentElement, { attributeFilter: ['data-theme'] }); return () => o.disconnect() }, [])
  return { tema, trocar: () => { const t = tema === 'dark' ? 'light' : 'dark'; document.documentElement.dataset.theme = t; localStorage.setItem('theme', t) } }
}
function useCheia() {
  const [cheia, set] = useState(false)
  useEffect(() => { const f = () => set(!!document.fullscreenElement); document.addEventListener('fullscreenchange', f); return () => document.removeEventListener('fullscreenchange', f) }, [])
  return { cheia, trocar: () => { (document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen?.())?.catch?.(() => {}) } }
}

const redondo = 'grid size-9 shrink-0 place-items-center rounded-full border border-linha text-tinta2 transition-colors hover:border-[var(--ln2)] hover:text-tinta'

export default function Casca({ children }: { children: ReactNode }) {
  const path = usePathname()!, router = useRouter(), { eu, pode, ajustes } = useEu(), { sair } = useSessao(), { repor } = useEstoque()
  const { fixa, aberta, fixar, eventos } = useLateral(), { tema, trocar } = useTema(), { cheia, trocar: trocaCheia } = useCheia()
  const [menu, setMenu] = useState(false), [busca, setBusca] = useState(false), [cartao, setCartao] = useState<'' | 'conta' | 'sino'>('')
  const dono = telaDe(path), telas = TELAS.filter((i) => !i.perm || pode(i.perm))
  useEffect(() => { setMenu(false); setCartao('') }, [path])
  useEffect(() => { const k = (e: KeyboardEvent) => { const c = e.metaKey || e.ctrlKey, l = e.key.toLowerCase(); if (c && l === 'k') { e.preventDefault(); setBusca((b) => !b) } if (c && l === 'b') { e.preventDefault(); fixar(!fixa) } if (e.key === 'Escape') { setMenu(false); setCartao('') } }; addEventListener('keydown', k); return () => removeEventListener('keydown', k) })
  useEffect(() => { if (!cartao) return; const f = (e: PointerEvent) => { if (!(e.target as HTMLElement).closest('[data-cartao]')) setCartao('') }; addEventListener('pointerdown', f); return () => removeEventListener('pointerdown', f) }, [cartao])
  const acabou = repor.filter((p) => p.current_stock <= 0).length

  const lateral = (celular: boolean) => { const larga = aberta || celular; return (
    <>
      <div className="flex h-10 shrink-0 items-center">
        <Link href="/dashboard" className="flex min-w-0 flex-1 items-center gap-3" aria-label="Gestão de Estoque: início"><Selo size={38} /><span className="tk-rot leading-tight"><b className="block text-[15px] font-semibold tracking-[-0.03em]">Estoque</b><small className="block max-w-[130px] truncate text-[12px] text-tinta2">{ajustes.nome || 'Gestão'}</small></span></Link>
        {!celular && <button type="button" onClick={() => fixar(!fixa)} aria-pressed={fixa} tabIndex={aberta ? 0 : -1} title={fixa ? 'Soltar o menu (⌘B)' : 'Fixar o menu aberto (⌘B)'} aria-label={fixa ? 'Soltar o menu' : 'Fixar o menu aberto'} className={`tk-rot grid size-8 shrink-0 place-items-center rounded-full border ${fixa ? 'border-transparent bg-[var(--btn)] text-[var(--btn-t)]' : 'border-linha text-tinta2 hover:text-tinta'}`}>{fixa ? <PinOff size={14} /> : <Pin size={14} />}</button>}
      </div>
      <nav aria-label="Seções do sistema" className="tk-sem-barra mt-4 min-h-0 flex-1 overflow-y-auto overflow-x-hidden pb-2">
        {MENU.map((g) => ({ ...g, itens: g.itens.filter((i) => !i.perm || pode(i.perm)) })).filter((g) => g.itens.length).map((g, i) => <div key={i} className={i ? 'mt-2' : ''}>{g.titulo && <p className="flex h-7 items-center px-[11px] text-[12px] text-tinta3">{larga ? <span className="tk-rot">{g.titulo}</span> : <span className="h-px w-[17px] bg-[var(--ln2)]" />}</p>}
          <ul className="grid grid-cols-[minmax(0,1fr)] gap-0.5">{g.itens.map((m) => { const n = m.href === '/purchases' ? repor.length : 0; return <li key={m.href}><Link href={m.href} className="tk-nav" title={larga ? undefined : m.nome} aria-current={dono?.href === m.href ? 'page' : undefined}><span className="relative shrink-0"><m.icone size={17} strokeWidth={1.8} aria-hidden />{n > 0 && !larga && <i className="absolute -right-1 -top-1 size-2 rounded-full bg-[var(--mal)]" />}</span><span className="tk-rot flex-1 truncate text-left">{m.nome}</span>{n > 0 && <span className="tk-rot rounded-full bg-[var(--mal-f)] px-1.5 font-mono text-[11px] text-black">{n > 99 ? '99+' : n}</span>}</Link></li> })}</ul></div>)}
      </nav>
      <div className="shrink-0 border-t border-linha pt-2">
        <Link href="/" className="tk-nav" title="Voltar ao site"><Globe size={17} strokeWidth={1.8} className="shrink-0" aria-hidden /><span className="tk-rot">Voltar ao site</span></Link>
        <button type="button" className="tk-nav" title="Sair" onClick={sair}><LogOut size={17} strokeWidth={1.8} className="shrink-0" aria-hidden /><span className="tk-rot">Sair</span></button>
      </div>
    </>
  ) }

  const linha = 'flex w-full items-center gap-3 rounded-[14px] px-3 py-2 text-left text-[13.5px] text-tinta2 hover:bg-[var(--sf)] hover:text-tinta'
  return (
    <div className="app-shell flex h-[100dvh] overflow-hidden bg-[var(--bg)]" data-lateral={aberta ? 'aberta' : 'fechada'}>
      <a href="#conteudo" className="sr-only focus:not-sr-only focus:absolute focus:left-3 focus:top-3 focus:z-50 focus:rounded-full focus:bg-[var(--btn)] focus:px-4 focus:py-2 focus:text-[var(--btn-t)]">Ir para o conteúdo</a>
      {busca && <Busca fechar={() => setBusca(false)} telas={telas} />}
      <aside {...eventos} className="tk-lateral no-print hidden shrink-0 flex-col overflow-hidden border-r border-linha px-3 pb-3 pt-4 lg:flex">{lateral(false)}</aside>
      {menu && <div className="fixed inset-0 z-40 lg:hidden"><button type="button" aria-label="Fechar menu" className="tk-veu absolute inset-0 bg-black/55" onClick={() => setMenu(false)} /><div className="tk-gaveta relative flex h-full w-[284px] flex-col border-r border-linha bg-[var(--bg)] px-3 py-4"><button type="button" aria-label="Fechar" onClick={() => setMenu(false)} className="absolute right-3 top-6 z-10 p-1"><X size={18} /></button>{lateral(true)}</div></div>}
      <div className="flex min-w-0 flex-1 flex-col">
        <header className="tk-topo no-print flex h-[60px] shrink-0 items-center gap-2 border-b border-linha px-3 sm:gap-3 sm:px-6">
          <button type="button" aria-label="Abrir menu" aria-expanded={menu} onClick={() => setMenu(true)} className={`${redondo} lg:hidden`}><Menu size={17} /></button>
          <p className="min-w-0 truncate text-[13.5px] font-medium">{dono?.nome ?? 'Estoque'}</p>
          <button type="button" onClick={() => setBusca(true)} aria-label="Buscar" className="ml-auto flex h-9 items-center gap-2.5 rounded-full border border-linha px-3 text-[13px] text-tinta2 transition-colors hover:border-[var(--ln2)] hover:text-tinta md:w-[260px]"><Search size={15} aria-hidden /><span className="hidden flex-1 text-left md:block">Buscar</span><kbd className="hidden rounded-md bg-[var(--sf)] px-1.5 py-0.5 text-[11px] md:block">⌘K</kbd></button>
          {pode('inventory_edit') && <Link href="/ai" aria-label="Análise com IA" title="Análise com IA" className={`${redondo} max-sm:hidden`}><Bot size={16} /></Link>}
          <button type="button" onClick={trocar} aria-label={tema === 'dark' ? 'Tema claro' : 'Tema escuro'} title={tema === 'dark' ? 'Tema claro' : 'Tema escuro'} className={`${redondo} max-sm:hidden`}>{tema === 'dark' ? <Sun size={16} /> : <Moon size={16} />}</button>
          <div className="relative" data-cartao>
            <button type="button" onClick={() => setCartao((c) => (c === 'sino' ? '' : 'sino'))} aria-expanded={cartao === 'sino'} aria-label={repor.length ? `Avisos: ${repor.length} produtos para repor` : 'Avisos'} className={`${redondo} relative`}><Bell size={16} />{repor.length > 0 && <span className="absolute -right-1 -top-1 grid h-4 min-w-4 place-items-center rounded-full bg-[var(--mal-f)] px-1 font-mono text-[10px] text-black">{repor.length > 99 ? '99+' : repor.length}</span>}</button>
            {cartao === 'sino' && <div className="tk-veu fixed inset-x-3 top-[56px] z-50 rounded-[22px] border border-linha bg-cd p-2 shadow-2xl sm:absolute sm:inset-x-auto sm:right-0 sm:top-11 sm:w-[330px]">
              <p className="px-3 pb-2 pt-2 text-[14px] font-medium">{repor.length ? `${repor.length} para repor${acabou ? `, ${acabou} sem nada` : ''}` : 'Tudo acima do mínimo'}</p>
              <ul className="max-h-[300px] overflow-y-auto">{repor.slice(0, 12).map((p) => <li key={p.id}><Link href={`/inventory?produto=${p.id}`} onClick={() => setCartao('')} className={linha}><span className="min-w-0 flex-1 truncate">{p.nome}</span><span className={`mk ${p.current_stock > 0 ? 'medio' : 'ruim'}`}>{p.current_stock > 0 ? quanto(p.current_stock, p.unidade) : 'Acabou'}</span></Link></li>)}</ul>
              {repor.length > 0 && <Link href="/purchases" className="bt cheio mt-2 w-full">Abrir a lista de compras</Link>}
            </div>}
          </div>
          <div className="relative" data-cartao>
            <button type="button" onClick={() => setCartao((c) => (c === 'conta' ? '' : 'conta'))} aria-expanded={cartao === 'conta'} aria-label="Sua conta" className="grid size-9 place-items-center overflow-hidden rounded-full bg-[var(--btn)] text-[14px] font-semibold text-[var(--btn-t)]">{eu.avatar_url ? <img src={eu.avatar_url} alt="" className="size-full object-cover" /> : (eu.name || eu.email).slice(0, 1).toUpperCase()}</button>
            {cartao === 'conta' && <div className="tk-veu absolute right-0 top-11 z-50 w-[264px] rounded-[22px] border border-linha bg-cd p-2 shadow-2xl">
              <div className="px-3 pb-2.5 pt-2"><b className="block truncate text-[14px] font-medium">{eu.name}</b><small className="block truncate text-[12px] text-tinta3">{nomePapel(eu.role)}, {eu.email}</small></div>
              <Link href="/profile" className={linha}><User size={15} />Seu perfil</Link>
              <button type="button" className={linha} onClick={trocar}>{tema === 'dark' ? <Sun size={15} /> : <Moon size={15} />}{tema === 'dark' ? 'Tema claro' : 'Tema escuro'}</button>
              <button type="button" className={linha} onClick={trocaCheia}>{cheia ? <Minimize2 size={15} /> : <Maximize2 size={15} />}{cheia ? 'Sair da tela cheia' : 'Tela cheia'}</button>
              <button type="button" className={linha} onClick={() => { sair() }}><LogOut size={15} />Sair</button>
            </div>}
          </div>
        </header>
        <main id="conteudo" className="min-w-0 flex-1 overflow-auto p-3 sm:p-5 lg:px-7 lg:py-6">{children}</main><Subir />
      </div>
    </div>
  )
}
