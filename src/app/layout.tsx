import type { Metadata, Viewport } from 'next'
import type { ReactNode } from 'react'
import { SITE } from '@/lib/site'
import './globals.css'

export const metadata: Metadata = {
  metadataBase: new URL(SITE.url),
  title: { default: `${SITE.nome}: saiba o que tem antes de faltar`, template: `%s | ${SITE.nome}` },
  description: SITE.descricao, applicationName: SITE.nome, manifest: '/manifest.webmanifest',
  icons: { icon: [{ url: '/favicon.ico', sizes: 'any' }, { url: '/brand/icone.svg', type: 'image/svg+xml' }], apple: '/apple-touch-icon.png' },
  openGraph: { type: 'website', locale: 'pt_BR', siteName: SITE.nome, title: SITE.nome, description: SITE.descricao, url: '/', images: [{ url: '/og.png', width: 1200, height: 630, alt: SITE.nome }] },
  twitter: { card: 'summary_large_image' },
}
export const viewport: Viewport = { themeColor: '#05080c', width: 'device-width', initialScale: 1 }
/** Antes de pintar: tema do painel e se a abertura toca (uma vez por aba, só no site; ?abertura repete). */
const ANTES = "(function(d){try{if(localStorage.getItem('theme')==='light')d.dataset.theme='light'}catch(e){}try{var r=/[?&]abertura/.test(location.search);if(matchMedia('(prefers-reduced-motion: reduce)').matches||(sessionStorage.getItem('abertura')&&!r))d.classList.add('sem-abertura')}catch(e){d.classList.add('sem-abertura')}})(document.documentElement)"
export default function Raiz({ children }: { children: ReactNode }) {
  return <html lang="pt-BR" suppressHydrationWarning><head><script dangerouslySetInnerHTML={{ __html: ANTES }} /></head><body>{children}</body></html>
}
