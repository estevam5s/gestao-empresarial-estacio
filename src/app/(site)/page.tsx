import type { Metadata } from 'next'
import Link from 'next/link'
import { ArrowUpRight } from 'lucide-react'
import Esfera from '@/components/site/esfera'
import { Botao, Chamada, Faixa, Flor, Octogono, Olho, Pilulas, Rabisco, SeloGira, Servicos, Titulo } from '@/components/site/pecas'
import { Papeis, Prove, Vitrine } from '@/components/site/vivos'
import { MODULOS } from '@/lib/site'
export const metadata: Metadata = { alternates: { canonical: '/' } }

const TELAS: [string, string, string][] = [['dashboard', 'Início', 'O dia em uma tela'], ['purchases', 'Compras', 'A lista pronta'], ['menu', 'Cardápio', 'O custo de cada prato'], ['alerts', 'Alertas', 'O que pede atenção'], ['menu-semana', 'Semana', 'O plano dos pratos'], ['financial', 'Financeiro', 'Caixa e meta'], ['reports', 'Relatórios', 'O que vende e o que encalha'], ['count', 'Contagem', 'Só a diferença']]
const DIA: [string, string, string, string][] = [['Antes de abrir', 'Alertas e compras', 'Veja o que acabou à noite, qual prato não sai hoje e leve a lista pronta ao fornecedor.', 'caipirinha'], ['Na cozinha', 'Entrada e uso', 'Chegou a mercadoria, um clique dá entrada. O que se perde ou se usa fica registrado com motivo.', 'camarao-grelhado'], ['Depois de fechar', 'Caixa e equipe', 'Lance o movimento do dia. Os 10% e a diária de cada pessoa saem calculados.', 'petiscos-variados']]
const GUIAS: [string, string, string, string, string][] = [['Para começar', 'Os seis primeiros passos, na ordem que dá menos retrabalho', '/primeiros-passos', 'pasteis', 'Guia'], ['Para quem cuida', 'Quatro papéis, doze permissões e o que cada pessoa enxerga', '/papeis', 'mural-historia', 'Acesso'], ['Para outro sistema', 'Como um site lê o estoque com uma chave que só lê', '/api-de-leitura', 'peixe-grelhado', 'API']]

export default function Inicio() {
  return <>
    <section className="heroi luz-e"><div className="w"><div className="heroi-g"><div><Olho claro>Estoque de restaurante, sem susto</Olho>
      <h1 data-linhas><span className="lin"><span>Saiba o que tem<Flor /></span></span><span className="lin"><span><span className="amigos" aria-hidden>{['camarao-grelhado', 'moqueca', 'caipirinha'].map((f) => <img key={f} src={`/site/${f}-p.webp`} alt="" width="84" height="84" />)}<i>kg</i></span>antes de faltar</span></span></h1>
      <p className="heroi-t" data-sobe>Produtos, compras, contagem, custo do prato e caixa do dia no mesmo lugar. Cada entrada e cada saída fica com o nome de quem fez.</p></div>
      <div className="bola"><Esfera /><SeloGira href="/como-funciona" rotulo="Ver como funciona" texto="veja o caminho do produto • da compra ao prato • " /></div></div>
      <div className="heroi-f"><Rabisco /><div data-zoom className="foto"><img src="/site/mural-capita.webp" alt="Bar do restaurante Pedacinho do Céu, com o mural do capitão atrás do balcão" width="1600" height="1066" fetchPriority="high" /></div><Octogono href="/login">Entrar</Octogono></div></div></section>
    <Faixa itens={MODULOS.slice(0, 9).map((m) => m.titulo)} />

    <section className="sec"><div className="w duo"><div className="torta" data-inclina><div className="torta-m" /><div className="torta-f"><img src="/site/peixe-pedacinho.webp" alt="Peixe grelhado servido em uma mesa do restaurante" width="675" height="900" loading="lazy" /></div></div>
      <div><Olho>Da prateleira ao prato</Olho><Titulo linhas={['Um número só,', 'para todo mundo']} /><p data-sobe className="tx">O peixe que entra na câmara fria é o mesmo que aparece na receita, no custo da moqueca e na lista de compras de amanhã. Mudou em um lugar, muda em todos, na hora.</p>
        <div className="barras" data-sobe><p>Exemplo de prateleira</p>{([['Camarão limpo', '4 kg, mínimo 5', 34, 1], ['Arroz', '38 kg, mínimo 15', 82, 0]] as const).map(([n, t, v, r]) => <div key={n}><span>{n}<b>{t}</b></span><em><i data-barra className={r ? 'r' : ''} style={{ width: `${v}%` }} /></em></div>)}</div><div data-sobe><Botao href="/como-funciona">Ver o caminho completo</Botao></div></div></div>
      <div className="pil-t"><Olho claro>O que entra na conta</Olho></div><Pilulas itens={[['Peixes e frutos do mar', 'camarao-grelhado'], ['Hortifrúti', 'moqueca'], ['Bebidas', 'caipirinha'], ['Salgados e frituras', 'pasteis'], ['Sobremesas', 'petit-gateau'], ['Secos e temperos', 'prato-casa'], ['Limpeza e descartáveis', 'ostras-gratinadas']]} /></section>

    <section className="sec luz-e"><div className="w"><div className="centro"><Olho>O que o painel faz</Olho><Titulo linhas={['Tudo que a despensa', 'conta todo dia']} /></div><Servicos itens={MODULOS.slice(0, 6)} /><div className="centro oct-c"><Octogono href="/recursos">Ver todos</Octogono></div></div></section>

    <section className="sec"><div className="w vit-w"><Olho>As telas de verdade</Olho><Titulo linhas={['Por dentro do painel']} /><p className="tx" data-sobe>Capturas do próprio sistema, com produtos e valores de exemplo.</p><Vitrine telas={TELAS} /></div></section>

    <section className="sec luz-e luz-d"><div className="w"><div className="centro"><Olho>Faça a conta</Olho><Titulo linhas={['Mexa na prateleira']} /><p className="tx" data-sobe>É a mesma conta que o painel faz para montar a lista de compras.</p></div><Prove /></div></section>

    <section className="sec"><div className="w"><div className="centro"><Olho>Quem vê o quê</Olho><Titulo linhas={['Cada um com', 'o que precisa']} /></div><Papeis /></div></section>

    <section className="sec luz-e"><div className="w"><div className="centro"><Olho>Um dia de trabalho</Olho><Titulo linhas={['Da porta fechada', 'à porta fechada']} /></div><ul className="dia">{DIA.map(([q, t, x, f]) => <li key={q} data-sobe><img src={`/site/${f}.webp`} alt="" loading="lazy" /><div><small>{q}</small><h3>{t}</h3><p>{x}</p></div></li>)}</ul></div></section>

    <section className="sec luz-d"><div className="w"><div className="centro"><Olho>Para ler antes</Olho><Titulo linhas={['Guias curtos']} /></div><ul className="guias">{GUIAS.map(([q, t, h, f, e]) => <li key={h} data-sobe><Link href={h}><span className="gf"><img src={`/site/${f}.webp`} alt="" loading="lazy" /><em>{e}</em></span><span className="gt"><small>{q}</small><b>{t}</b><i>Ler<ArrowUpRight size={16} /></i></span></Link></li>)}</ul></div></section>
    <Faixa itens={['Entrada', 'Venda', 'Perda', 'Uso na cozinha', 'Contagem', 'Receita', 'Diária', 'Meta do mês']} />
    <Chamada />
  </>
}
