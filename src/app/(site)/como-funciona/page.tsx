import type { Metadata } from 'next'
import { Botao, Capa, Chamada, Olho, Titulo } from '@/components/site/pecas'
import { Prove } from '@/components/site/vivos'
export const metadata: Metadata = { title: 'Como funciona', description: 'O caminho de um produto no sistema: da compra à prateleira, da receita ao prato e ao relatório.', alternates: { canonical: '/como-funciona' } }
const CAMINHO: [string, string, string, string][] = [
  ['A mercadoria chega', 'Quem recebe confere a nota e dá entrada. O saldo sobe e nasce a primeira linha do registro, com nome e hora.', '+ 8 kg', 'Saldo: 12 kg'],
  ['O custo se espalha', 'O camarão mudou de preço. Todo prato que leva camarão recalcula o custo e a sobra na mesma hora.', 'R$ 62 o quilo', 'Pratos com camarão recalculados'],
  ['A cozinha usa', 'Venda, uso ou perda saem com motivo separado. Tentou tirar mais do que há, o sistema recusa e mostra o saldo.', '- 3,5 kg', 'Saldo: 8,5 kg'],
  ['O aviso aparece', 'Chegou no mínimo, entra em Alertas e na lista de compras. Se um prato do dia ficou sem ingrediente, ele diz qual.', 'mínimo 9 kg', 'Situação: Repor'],
  ['A lista se monta', 'O sistema soma o mínimo com a saída média dos últimos 30 dias e sugere quanto comprar para a semana.', 'comprar 13 kg', 'Custo estimado antes de sair'],
  ['A contagem confere', 'Na segunda, alguém conta a câmara fria. O que não bater vira um ajuste, com a diferença em dinheiro.', 'faltou 0,5 kg', 'R$ 31 a investigar'],
]
export default function P() { return <><Capa olho="O caminho do produto" linhas={['Da nota fiscal', 'ao prato']} texto="Siga um camarão por dentro do sistema. Os números abaixo são um exemplo."><Botao href="/primeiros-passos">Começar pelo cadastro</Botao></Capa>
  <section className="sec"><div className="w"><ol className="cam">{CAMINHO.map(([t, x, a, b], i) => <li key={t} data-sobe><b className="cam-n">{i + 1}</b><div><h2>{t}</h2><p>{x}</p></div><p className="cam-v"><strong>{a}</strong><span>{b}</span></p></li>)}</ol></div></section>
  <section className="sec luz-e luz-d"><div className="w"><div className="centro"><Olho>Agora com você</Olho><Titulo linhas={['Mexa nos números']} /></div><Prove /></div></section>
  <section className="sec"><div className="w duo topo-d"><div><Olho>Por baixo</Olho><Titulo linhas={['Por que o saldo', 'não se perde']} /></div><div className="prosa" data-sobe><p>O saldo e o registro são gravados juntos, pelo banco de dados. Ou entram os dois, ou não entra nenhum.</p><p>Se duas pessoas tiram o mesmo produto ao mesmo tempo, o banco faz uma por vez. A segunda já vê o saldo novo.</p><p>Ninguém edita nem apaga uma movimentação, nem o administrador. Para corrigir, faz-se a contrária, e as duas ficam à vista.</p></div></div></section><Chamada /></> }
