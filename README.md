<p align="center"><img src="docs/marca/icone.svg" width="96" alt="Gestão de Estoque"></p>
<h1 align="center">Gestão de Estoque</h1>
<p align="center">Produtos, compras, contagem, cardápio com custo, caixa do dia e equipe de um restaurante, no mesmo lugar e com o nome de quem fez cada coisa.</p>
<p align="center"><a href="https://gestao-estoque.77-216-203-35.sslip.io">Abrir o site</a></p>

![Painel, com dados de exemplo](docs/telas/tela-dashboard.webp)

## Sumário

[O que tem](#o-que-tem) · [Como é feito](#como-é-feito) · [Rodar no computador](#rodar-no-computador) · [Publicar](#publicar) · [Segurança](#segurança) · [Marca](#marca)

## O que tem

- **Site público** (`src/app/(site)`): início, recursos (uma página por parte), como funciona, primeiros passos, papéis, API, perguntas, novidades, sobre, contato e nove documentos em `/legal`. Os textos ficam em `src/lib/site.ts` e `src/lib/legal.ts`.
- **Painel** (`src/app/(painel)`): 22 telas, tema claro e escuro, menu lateral que abre com o mouse e pode ficar fixo (⌘B), busca por ⌘K.
- **API de leitura** em `/api/v1/{produtos,movimentacoes,cardapio}`, com chave criada no painel.

## Como é feito

| Parte | O que faz |
|---|---|
| Next.js 16 | Compila o site e o painel em arquivos estáticos (`out/`) |
| `servidor/servidor.mjs` | Entrega os arquivos, faz o login e repassa ao banco só o que a conta pode. Node puro, sem dependências |
| PostgREST e PostgreSQL | Cada tabela confere a permissão de quem pede |
| `banco/` | `banco.sql` (base), `regras.sql` (origem das regras) e `v2.sql` (versão 2.0; pode rodar de novo) |

O saldo é escrito pelo banco junto com a movimentação, que ninguém edita nem apaga.

## Rodar no computador

`npm install`, um PostgreSQL com os três arquivos de `banco/`, um PostgREST e o servidor com `JWT_SECRET`, `SESSAO_SECRET`, `REST_URL` e `APP_URL`. Depois `npm run dev` (porta 9931, repassa a `127.0.0.1:9930`). Nunca aponte para o banco de produção.

## Publicar

De uma cópia fora do HD: `npm install && npx next build && deploy/deploy.sh`. O script guarda uma cópia do banco em `/opt/gestao-estacio/copias`, aplica `v2.sql`, monta a imagem e recria os contêineres. Os nomes internos seguem `gestao-estacio`. Voltar: `docker tag gestao-estacio:anterior gestao-estacio:1` e recriar.

Conta nova ou senha perdida: `docker exec gestao-estacio node servidor/conta.mjs e-mail "Nome" admin`.

## Segurança

Senhas em scrypt, sessão em cookie que a página não lê, limite de tentativas, checagem de origem, CSP por página e histórico escrito pelo banco. Sem cadastro aberto.

## Marca

Três prateleiras que formam um E, com a caixa que falta. Limão `#CEF12B`, quase preto `#05080C`, claro `#F4F7F2`. Space Grotesk e Figtree no site, Geist no painel. Arquivos em `docs/marca`.
