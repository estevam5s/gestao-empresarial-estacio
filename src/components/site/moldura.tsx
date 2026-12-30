import type { ReactNode } from 'react'
import Script from 'next/script'
import Abertura from './abertura'
import Efeitos from './efeitos'
import { Rodape, Topo } from './casca'
import '@/app/site.css'
const PORTAL = 'https://sistemas.estevamsouza.com.br'
export default function Moldura({ children }: { children: ReactNode }) {
  return <div className="st"><Abertura /><noscript><style>{'#ab{display:none}'}</style></noscript><Topo /><main id="conteudo">{children}</main><Rodape /><Efeitos />
    <Script src="/topo.js" strategy="afterInteractive" /><Script src={`${PORTAL}/m.js`} data-s="gestao-estoque.77-216-203-35.sslip.io" strategy="lazyOnload" /></div>
}
