import type { Metadata } from 'next'
import type { ReactNode } from 'react'
import Porteiro from '@/components/painel/porteiro'
export const metadata: Metadata = { robots: { index: false, follow: false } }
export default function Layout({ children }: { children: ReactNode }) { return <Porteiro>{children}</Porteiro> }
