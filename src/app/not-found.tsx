import type { Metadata } from 'next'
import Moldura from '@/components/site/moldura'
import { Botao, Capa } from '@/components/site/pecas'
export const metadata: Metadata = { title: 'Página não encontrada', robots: { index: false } }
export default function NaoAchou() { return <Moldura><Capa olho="Erro 404" linhas={['Esta prateleira', 'está vazia']} texto="O endereço não existe ou mudou de nome."><Botao href="/">Ir para o início</Botao><Botao href="/recursos" linha>Ver os recursos</Botao></Capa></Moldura> }
