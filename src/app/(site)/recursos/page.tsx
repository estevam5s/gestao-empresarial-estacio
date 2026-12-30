import type { Metadata } from 'next'
import { Botao, Capa, Chamada, Servicos } from '@/components/site/pecas'
import { MODULOS } from '@/lib/site'
export const metadata: Metadata = { title: 'Recursos', description: 'As doze partes do sistema: produtos, compras, contagem, alertas, cardápio, caixa, equipe, relatórios, IA, acesso e API.', alternates: { canonical: '/recursos' } }
export default function P() { return <><Capa olho={`${MODULOS.length} partes, um banco só`} linhas={['O que dá', 'para fazer']} texto="Cada parte tem uma página com o que ela faz, como se usa e o que ela não faz."><Botao href="/primeiros-passos">Por onde começar</Botao></Capa><section className="sec"><div className="w"><Servicos /></div></section><Chamada /></> }
