import type { Metadata } from 'next'
import type { ReactNode } from 'react'
export const metadata: Metadata = { title: 'Entrar', description: 'Entrada do painel de gestão de estoque.', alternates: { canonical: '/login' } }
export default function Layout({ children }: { children: ReactNode }) { return children }
