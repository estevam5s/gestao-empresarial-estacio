/** O guia do painel. Só descreve o que as telas fazem. */
export const GUIA: { id: string; titulo: string; texto: string; href?: string; passos: [string, string][] }[] = [
  { id: 'comecar', titulo: 'Começar', texto: 'A ordem que dá menos retrabalho.', href: '/inventory', passos: [
    ['1. Cadastre os produtos', 'Nome, unidade em que você compra, custo e quanto há hoje. O que já está na prateleira entra como estoque inicial.'],
    ['2. Defina o mínimo de cada um', 'Quando a quantidade chega nele, o produto entra em Alertas e na lista de compras. Mínimo zero só avisa quando acabar.'],
    ['3. Monte as receitas', 'Em Cardápio, diga quanto de cada produto vai no prato. O custo do prato passa a seguir o custo dos produtos.'],
    ['4. Crie as contas da equipe', 'Em Usuários. A senha provisória aparece uma vez; a pessoa troca no Perfil.']] },
  { id: 'movimentar', titulo: 'Entradas e saídas', texto: 'Toda mudança de quantidade vira uma linha com nome e hora.', href: '/movements', passos: [
    ['Entrada', 'Use o botão Entrada em Produtos, ou "A compra chegou" em Compras para dar entrada na lista inteira.'],
    ['Venda ou retirada', 'Retirar pergunta o motivo. Venda conta pelo preço; uso na cozinha e perda contam pelo custo.'],
    ['Errei a quantidade', 'Faça a movimentação contrária. O erro fica no registro, porque nada se apaga ali.'],
    ['Não deixa tirar', 'O banco recusa saída maior que o saldo e mostra quanto há. Se a prateleira tem mais, faça uma contagem.']] },
  { id: 'compras', titulo: 'Compras', texto: 'A lista junta o mínimo com o que saiu nos últimos 30 dias.', href: '/purchases', passos: [
    ['Para quantos dias', 'Uma semana, duas ou um mês. O período inicial fica em Ajustes.'],
    ['Mandar a lista', 'Copie, imprima, baixe no Excel ou abra no WhatsApp já escrita.'],
    ['Quando chegar', 'Confira a mercadoria, acerte as quantidades e clique em "A compra chegou".']] },
  { id: 'contagem', titulo: 'Contagem', texto: 'Contou a prateleira, o sistema lança só a diferença.', href: '/count', passos: [
    ['Contar', 'Digite o que achou ou clique em Bateu. Dá para parar e voltar depois, no mesmo aparelho.'],
    ['Fechar', 'Mostra quanto faltou e quanto sobrou pelo custo, antes de gravar.'],
    ['Aviso de mudança', 'Se alguém mexeu no produto depois que você contou, o sistema avisa para conferir.']] },
  { id: 'cardapio', titulo: 'Cardápio e semana', texto: 'Pratos, custo e o plano dos próximos dias.', href: '/menu', passos: [
    ['Sobra', 'É a parte do preço que resta depois dos ingredientes. Não desconta salário, gás nem imposto.'],
    ['Dá para', 'Quantos pratos ainda saem com o que há. Quem limita é o ingrediente mais curto.'],
    ['Semana', 'Escolha os pratos de cada dia e quantos espera vender. O sistema soma os ingredientes e mostra o que falta comprar.']] },
  { id: 'caixa', titulo: 'Caixa do dia', texto: 'O movimento e os 10% dos garçons.', href: '/financial', passos: [
    ['Lançar', 'Digite o movimento. Os 10% saem sozinhos e dá para mudar.'],
    ['Pagamento da equipe', 'Ao salvar o dia, nasce a diária de cada pessoa ativa, pela regra da função.'],
    ['Corrigir um dia', 'Edite na lista. Diária que já foi paga não muda.'],
    ['Meta', 'Defina em Ajustes. O Financeiro mostra quanto falta e quanto seria preciso por dia.']] },
  { id: 'equipe', titulo: 'Equipe', texto: 'Funcionários, presença, regras e pagamentos.', href: '/employees', passos: [
    ['Regras', 'Diária fixa, percentual do movimento ou o maior dos dois. O percentual dos garçons é dividido entre os ativos.'],
    ['Presença', 'Falta, folga e férias tiram a diária daquele dia. Atestado mantém.'],
    ['Pagar', 'O sistema não transfere dinheiro. Pague no banco e depois marque como pago, um ou vários de uma vez.']] },
  { id: 'contas', titulo: 'Contas e acesso', texto: 'Cada pessoa com a própria conta.', href: '/profile', passos: [
    ['Senha', 'Troque no Perfil. Tem que ter dez caracteres ou mais. Quem esqueceu pede uma provisória ao administrador.'],
    ['Outro aparelho aberto', 'No Perfil, "Sair dos outros aparelhos" encerra todas as sessões menos a sua.'],
    ['Papéis', 'Administrador, Gerente, Estoquista e Consulta. O que cada um pode está em Permissões.']] },
  { id: 'atalhos', titulo: 'Atalhos', texto: 'No Windows e no Linux, troque ⌘ por Ctrl.', passos: [['⌘K', 'Busca produto, prato, fornecedor ou tela.'], ['⌘B', 'Fixa ou solta o menu lateral.'], ['Esc', 'Fecha a janela que estiver aberta.']] },
]
