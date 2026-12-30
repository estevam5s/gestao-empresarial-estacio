import type { Metadata } from 'next'
import { Capa } from '@/components/site/pecas'
import Link from 'next/link'
import { ArrowUpRight } from 'lucide-react'
import { LEGAL, LEGAL_DATA } from '@/lib/legal'
export const metadata: Metadata = { title: 'Documentos legais', description: 'Termos, privacidade, cookies, LGPD, licença, tratamento de dados, retenção, SLA e segurança.', alternates: { canonical: '/legal' } }
export default function P() { return <><Capa olho="Documentos" linhas={['Tudo por', 'escrito']} texto={`Nove documentos curtos, atualizados em ${LEGAL_DATA}.`} /><section className="sec"><div className="w"><ul className="servs">{LEGAL.map((d) => <li key={d.slug} data-sobe><Link className="serv" href={`/legal/${d.slug}`}><span className="serv-m"><h3>{d.titulo}</h3></span><span className="serv-r larga">{d.resumo}</span><span className="seta"><ArrowUpRight size={24} /></span></Link></li>)}</ul></div></section></> }
