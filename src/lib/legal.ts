export type Secao = { h: string; p?: string[]; l?: string[] };
export type DocLegal = { slug: string; titulo: string; resumo: string; secoes: Secao[] };

/** Mudou o texto? Atualize as duas datas. */
export const LEGAL_DATA = '30 de dezembro de 2026';
export const LEGAL_ISO = '2026-12-30';
/** Endereço medido pelo Portal de Sistemas para o quadro do SLA. */
export const LEGAL_URL = 'https://gestao-estoque.77-216-203-35.sslip.io';

/** Os textos descrevem o que o código faz hoje. Mudou cookie, login ou fornecedor, mude aqui também. */
export const LEGAL: DocLegal[] = [
  {
    slug: "termos",
    titulo: "Termos de Uso",
    resumo: "O que você pode e não pode fazer, e o que esperar do sistema.",
    secoes: [
      {
        h: "1. O que é",
        p: [
          "O sistema interno do restaurante Pedacinho do Céu para produtos, fornecedores, cardápio com receita e custo, caixa do dia, equipe e pagamentos.",
          "Ele não transfere dinheiro, não emite nota fiscal e não substitui o contador."
        ]
      },
      {
        h: "2. Quem pode usar",
        p: [
          "Só usa quem recebeu uma conta do administrador do restaurante. Não há cadastro.",
          "A conta é pessoal. O que cada pessoa cria, altera ou exclui fica no histórico com o nome dela."
        ]
      },
      {
        h: "3. O que não pode",
        p: [
          "Tentar entrar sem autorização, testar senhas, derrubar o serviço ou procurar falhas sem combinar antes. Se achou uma falha, avise pelo formulário de contato.",
          "Emprestar a senha ou usar os dados do restaurante fora do trabalho.",
          "Copiar telas, textos ou marca para se passar pelo sistema."
        ]
      },
      {
        h: "4. Limites",
        p: [
          "Os números dependem do que foi lançado. As respostas da análise com IA são sugestões e podem errar.",
          "O sistema é oferecido como está. O responsável responde por danos causados por dolo ou culpa e nos casos em que a lei não permite afastar a responsabilidade, inclusive o Código de Defesa do Consumidor quando ele se aplicar."
        ]
      },
      {
        h: "5. Preço",
        p: [
          "É um sistema interno: não há plano, assinatura nem cobrança."
        ]
      },
      {
        h: "6. Mudanças, lei e foro",
        p: [
          "As páginas funcionam pelo teclado (Tab, Enter e Esc). Se alguma parte não funcionar com o seu leitor de tela, avise pelo contato que ela é corrigida.",
          "Se estes termos mudarem, a data no topo da página muda junto.",
          "Vale a lei brasileira. O foro é o da comarca de Florianópolis, Santa Catarina, sem tirar do consumidor o direito de usar o foro da própria cidade."
        ]
      }
    ]
  },
  {
    slug: "privacidade",
    titulo: "Política de Privacidade",
    resumo: "Quais dados são tratados, para quê e com quem.",
    secoes: [
      {
        h: "1. Quem é responsável",
        p: [
          "Quem decide sobre os dados é o Bar e Restaurante Pedacinho do Céu, na Praia do Pântano do Sul, 430, Florianópolis, Santa Catarina (controlador). O sistema é feito e mantido por Estevam Souza, desenvolvedor, pessoa física, no Brasil. Fale por aqui: [formulário de contato](https://www.estevamsouza.com.br/contact). Ele trata os dados em nome do restaurante (operador)."
        ]
      },
      {
        h: "2. Dados de quem visita o site",
        l: [
          "Conversa do chat: o que você escrever, os arquivos que mandar e o e-mail, se você deixar. Serve para responder e retomar o assunto, e fica no servidor de atendimento do responsável (Chatwoot, na Contabo). Não mande senha nem documento.",
          "Registro técnico do servidor: IP, horário e endereço pedido, para segurança e para resolver defeitos."
        ],
        p: [
          "Base legal: legítimo interesse em manter o site seguro e responder quem escreve (LGPD, art. 7º, IX)."
        ]
      },
      {
        h: "3. Dados de quem entra no sistema",
        l: [
          "Conta: nome, e-mail, papel, foto (se enviada) e data das entradas. A senha fica só como resumo (scrypt), que não dá para reverter.",
          "Equipe: nome, contato, função, presença, dados bancários e pagamentos.",
          "Fornecedores: nome, contato e documento, quando informado.",
          "Histórico: o que foi feito, por quem e quando."
        ]
      },
      {
        h: "4. Com quem os dados passam",
        l: [
          "Contabo, empresa alemã: servidor próprio, fora do Brasil, onde ficam as páginas, o banco de dados e os logins. Também guarda o registro dos pedidos recebidos.",
          "NVIDIA, Estados Unidos: resposta da Análise com IA. Recebe nomes e números de produtos, pratos e caixa. Dados de funcionários não são enviados."
        ],
        p: [
          "Nada é vendido nem usado para anúncio. Pode haver entrega por ordem judicial."
        ]
      },
      {
        h: "5. Fora do Brasil",
        p: [
          "Parte desses fornecedores fica fora do Brasil, e a transferência segue os contratos de tratamento de dados que cada um oferece (LGPD, arts. 33 a 36)."
        ]
      },
      {
        h: "6. Por quanto tempo",
        p: [
          "Os prazos estão na [Política de Retenção e Descarte](/legal/retencao)."
        ]
      },
      {
        h: "7. Seus direitos",
        p: [
          "Você pode pedir confirmação, acesso, correção, cópia ou eliminação dos seus dados, e se opor ao tratamento, pelo [formulário de contato](https://www.estevamsouza.com.br/contact) ou direto com o restaurante. A resposta sai em até 15 dias. Se não ficar satisfeito, procure a [ANPD](https://www.gov.br/anpd)."
        ]
      },
      {
        h: "8. Crianças e adolescentes",
        p: [
          "O sistema é usado só pela equipe do restaurante. Jovem aprendiz só é cadastrado com contrato de trabalho e a autorização do responsável que a lei exige."
        ]
      },
      {
        h: "9. Inteligência artificial",
        p: [
          "O responsável não usa os dados para treinar modelo de inteligência artificial, e só faria isso com autorização por escrito de quem é dono deles.",
          "A pergunta feita na Análise com IA vai para a NVIDIA só para gerar a resposta. Dados de funcionários não são enviados."
        ]
      },
      {
        h: "10. E-mail de divulgação",
        p: [
          "O sistema não envia e-mail de divulgação."
        ]
      },
      {
        h: "11. Ver, corrigir e apagar",
        p: [
          "Quem entra no sistema vê os próprios dados nas telas dele. Para receber uma cópia, corrigir ou apagar, use o [formulário de contato](https://www.estevamsouza.com.br/contact). O pedido é grátis e não precisa de justificativa."
        ]
      }
    ]
  },
  {
    slug: "cookies",
    titulo: "Política de Cookies",
    resumo: "O que fica guardado no seu navegador.",
    secoes: [
      {
        h: "1. Visitando o site",
        p: [
          "As páginas públicas não gravam cookie. O site não usa cookie de anúncio. A contagem de visitas é própria, do Portal de Sistemas do responsável, e não usa cookie.","`abertura`: marca que a animação de entrada já tocou, para não repetir. Some ao fechar a aba.",
          "Chat: se você mandar mensagem, o navegador guarda o código da conversa, para você continuar de onde parou. Sem mensagem, nada é guardado pelo chat."
        ]
      },
      {
        h: "2. Entrando no sistema",
        l: [
          "`gestao`: cookie da sessão, que o código da página não consegue ler. Vale por até 12 horas ou até você sair.",
          "`theme`: escolha entre tema claro e escuro.",
          "`lateral`: se o menu do painel fica fixo ou recolhido.",
          "`estoque-vista`: se você prefere os produtos em lista ou em cartões.",
          "`estoque-compras` e `estoque-contagem`: a lista de compras e a contagem que você deixou pela metade neste aparelho.",
          "Conversa da Análise com IA: fica só nesta aba e some quando ela é fechada."
        ],
        p: [
          "São dados necessários ou de preferência sua. Nenhum serve para publicidade."
        ]
      },
      {
        h: "3. Como apagar",
        p: [
          "Limpe os dados do site nas configurações do navegador. Quem estiver conectado precisará entrar de novo."
        ]
      }
    ]
  },
  {
    slug: "lgpd",
    titulo: "LGPD: como cumprimos",
    resumo: "Como a Lei Geral de Proteção de Dados é seguida na prática.",
    secoes: [
      {
        h: "1. Papéis",
        p: [
          "Quem decide sobre os dados é o Bar e Restaurante Pedacinho do Céu, na Praia do Pântano do Sul, 430, Florianópolis, Santa Catarina (controlador). O sistema é feito e mantido por Estevam Souza, desenvolvedor, pessoa física, no Brasil. Fale por aqui: [formulário de contato](https://www.estevamsouza.com.br/contact). Ele trata os dados em nome do restaurante (operador)."
        ]
      },
      {
        h: "2. Princípios na prática",
        l: [
          "Necessidade: dados bancários e pagamentos só aparecem para administrador e gerente.",
          "Necessidade: dados de funcionários não vão para a IA.",
          "Transparência: estas páginas dizem o que é tratado e onde fica.",
          "Segurança: medidas descritas na [Política de Segurança da Informação](/legal/seguranca-informacao)."
        ]
      },
      {
        h: "3. Bases legais usadas",
        l: [
          "Execução do serviço: manter conectado quem tem acesso e mostrar os dados lançados.",
          "Legítimo interesse: segurança, combate a abuso e resposta a quem escreve.",
          "Cumprimento de obrigação legal e do contrato de trabalho: dados da equipe lançados pelo restaurante."
        ]
      },
      {
        h: "4. Fornecedores que tratam dados",
        l: [
          "Contabo, empresa alemã: servidor próprio, fora do Brasil, onde ficam as páginas, o banco de dados e os logins. Também guarda o registro dos pedidos recebidos.",
          "NVIDIA, Estados Unidos: resposta da Análise com IA. Recebe nomes e números de produtos, pratos e caixa. Dados de funcionários não são enviados."
        ]
      },
      {
        h: "5. Pedidos sobre dados pessoais",
        p: [
          "Estevam Souza recebe os pedidos pelo [formulário de contato](https://www.estevamsouza.com.br/contact) e resolve junto com o restaurante. Diga qual sistema e qual pedido; não mande senha nem documento na primeira mensagem.",
          "A resposta sai em até 15 dias."
        ]
      },
      {
        h: "6. Incidente",
        p: [
          "Se um incidente puder causar risco ou dano relevante, a ANPD e as pessoas afetadas são avisadas em até 3 dias úteis, como pede a Resolução CD/ANPD nº 15/2024."
        ]
      }
    ]
  },
  {
    slug: "licenca",
    titulo: "Licença de Uso do Software",
    resumo: "O que a licença permite.",
    secoes: [
      {
        h: "1. De quem é",
        p: [
          "O código e as telas da Gestão de Estoque são de Estevam Souza, com todos os direitos reservados (Leis 9.609/1998 e 9.610/1998). O repositório é próprio e não tem licença de código aberto.",
          "O nome, a marca e as fotos do Pedacinho do Céu são do restaurante."
        ]
      },
      {
        h: "2. O que quem tem acesso pode fazer",
        p: [
          "Usar o sistema para a finalidade dele, enquanto o acesso estiver liberado. A licença é pessoal, sem exclusividade e não pode ser repassada.",
          "Os dados lançados continuam sendo de quem os lançou."
        ]
      },
      {
        h: "3. O que não pode",
        p: [
          "Copiar, vender, alugar, publicar o código ou criar um produto derivado sem autorização por escrito. A engenharia reversa só é permitida nos casos previstos em lei."
        ]
      },
      {
        h: "4. Partes de terceiros",
        p: [
          "Bibliotecas de código aberto usadas no sistema continuam com as licenças delas."
        ]
      },
      {
        h: "5. Fim da licença",
        p: [
          "O acesso termina quando o responsável o retira ou quando estas regras são descumpridas."
        ]
      }
    ]
  },
  {
    slug: "dados",
    titulo: "Acordo de Tratamento de Dados (operador)",
    resumo: "Regras para tratar dados em nome do restaurante que usa o sistema.",
    secoes: [
      {
        h: "1. Quando vale",
        p: [
          "Vale para os dados que o Pedacinho do Céu guarda no sistema: equipe, dados bancários, pagamentos, fornecedores e movimento do dia."
        ]
      },
      {
        h: "2. Papéis",
        p: [
          "O restaurante é o controlador: decide quais dados entram e por quê. Estevam Souza é o operador: trata os dados só para prestar o serviço e seguindo as instruções do restaurante (LGPD, art. 39)."
        ]
      },
      {
        h: "3. Obrigações do operador",
        l: [
          "Usar os dados só para a finalidade combinada.",
          "Manter sigilo e dar acesso só a quem precisa.",
          "Aplicar as medidas da [Política de Segurança da Informação](/legal/seguranca-informacao).",
          "Avisar o restaurante em até 48 horas depois de confirmar um incidente com os dados dele.",
          "Ajudar o restaurante a responder pedidos de titulares e da ANPD."
        ]
      },
      {
        h: "4. Suboperadores",
        l: [
          "Contabo, empresa alemã: servidor próprio, fora do Brasil, onde ficam as páginas, o banco de dados e os logins. Também guarda o registro dos pedidos recebidos.",
          "NVIDIA, Estados Unidos: resposta da Análise com IA. Recebe nomes e números de produtos, pratos e caixa. Dados de funcionários não são enviados."
        ],
        p: [
          "Um fornecedor novo é informado nesta página antes de começar a tratar os dados."
        ]
      },
      {
        h: "5. Obrigações do restaurante",
        p: [
          "Ter base legal para os dados, informar as pessoas, manter a lista de acessos em dia e não lançar dado sensível que o sistema não peça."
        ]
      },
      {
        h: "6. Fim do serviço",
        p: [
          "Os dados são devolvidos ou apagados em até 30 dias, salvo o que a lei mandar guardar."
        ]
      }
    ]
  },
  {
    slug: "retencao",
    titulo: "Política de Retenção e Descarte de Dados",
    resumo: "Por quanto tempo cada dado fica e como é apagado.",
    secoes: [
      {
        h: "1. Prazos",
        l: [
          "Produtos, caixa e movimentos: enquanto o restaurante precisar deles para a operação e para cumprir a lei.",
          "Equipe e pagamentos: pelo prazo que a lei trabalhista pede; depois são excluídos pelo administrador.",
          "Conta de quem saiu: desativada na hora e excluída pelo administrador.",
          "Histórico de uso: sem prazo automático; limpo pelo responsável."
        ]
      },
      {
        h: "2. Como é apagado",
        p: [
          "O que tem prazo automático some sozinho. O resto é apagado do banco pelo responsável, por limpeza manual ou a pedido do titular."
        ]
      },
      {
        h: "3. Cópias de segurança",
        p: [
          "O administrador pode baixar uma cópia dos dados na tela Cópia dos dados.",
          "Um dado apagado pode continuar em uma cópia de segurança até ela ser substituída. Se a cópia for restaurada, a exclusão é refeita."
        ]
      },
      {
        h: "4. Quando não apagamos na hora",
        p: [
          "Quando a lei manda guardar (documentos fiscais, de trabalho e de pagamento) ou quando o dado é prova em uma disputa."
        ]
      },
      {
        h: "5. Como pedir",
        p: [
          "Pelo [formulário de contato](https://www.estevamsouza.com.br/contact), com resposta em até 15 dias."
        ]
      }
    ]
  },
  {
    slug: "sla",
    titulo: "Acordo de Nível de Serviço (SLA)",
    resumo: "A meta de disponibilidade, os números medidos e o atendimento.",
    secoes: [
      {
        h: "1. O que este acordo cobre",
        p: [
          "O endereço público da Gestão de Estoque e as telas que ele abre."
        ]
      },
      {
        h: "2. Meta e medição",
        p: [
          "A meta é ficar no ar 99,5% do tempo. Uma checagem externa abre o endereço a cada 5 minutos; se falhar, tenta até três vezes antes de contar como queda. O resultado dos últimos 30 dias aparece no quadro desta página.",
          "É uma meta, não uma garantia: não há crédito nem multa por parada."
        ]
      },
      {
        h: "3. Atendimento",
        l: [
          "Falha de segurança ou suspeita de vazamento: tratada antes de tudo.",
          "Sistema fora do ar: correção no mesmo dia, sempre que possível.",
          "Defeito que não impede o uso e sugestão: sem prazo fixo."
        ],
        p: [
          "Canal: [formulário de contato](https://www.estevamsouza.com.br/contact)."
        ]
      },
      {
        h: "4. Manutenção",
        p: [
          "Uma atualização troca a versão no ar sem parar o sistema na maior parte das vezes. Pode haver alguns segundos de falha, sem aviso."
        ]
      },
      {
        h: "5. Fora deste acordo",
        p: [
          "Internet de quem acessa e parada de fornecedores: Contabo, NVIDIA."
        ]
      },
      {
        h: "6. Prazos contratados",
        p: [
          "Quem precisar de prazo garantido precisa de um contrato próprio, por escrito."
        ]
      }
    ]
  },
  {
    slug: "seguranca-informacao",
    titulo: "Política de Segurança da Informação",
    resumo: "Como o sistema e os dados são protegidos.",
    secoes: [
      {
        h: "1. Objetivo",
        p: [
          "Proteger a confidencialidade, a integridade e a disponibilidade das informações, com medidas proporcionais ao risco de cada dado."
        ]
      },
      {
        h: "2. Medidas em vigor",
        l: [
          "Quatro papéis e doze permissões, conferidos no banco a cada leitura e gravação.",
          "Banco de dados próprio, separado dos outros sistemas do servidor, com permissão conferida em cada tabela.",
          "Limite de tentativas de entrada, e de 40 perguntas por hora na Análise com IA.",
          "Histórico com o nome de quem fez cada mudança.",
          "HTTPS em todos os endereços e HSTS. Política de conteúdo (CSP) que recusa origens desconhecidas e só deixa o Portal de Sistemas do responsável abrir o sistema em moldura."
        ]
      },
      {
        h: "3. Acesso",
        p: [
          "Cada pessoa tem só o acesso de que precisa. Quem sai da equipe perde o acesso.",
          "Chaves que dão acesso ao banco ficam só no servidor, nunca no navegador."
        ]
      },
      {
        h: "4. Mudanças no sistema",
        p: [
          "O código fica em repositório privado com histórico, e a versão anterior continua disponível para voltar atrás se uma atualização falhar."
        ]
      },
      {
        h: "5. Incidentes",
        l: [
          "Conter: tirar o acesso e trocar as chaves afetadas.",
          "Investigar pelos registros disponíveis.",
          "Corrigir e registrar a causa.",
          "Avisar a ANPD e as pessoas afetadas quando houver risco ou dano relevante."
        ]
      },
      {
        h: "6. Achou uma falha?",
        p: [
          "Avise pelo [formulário de contato](https://www.estevamsouza.com.br/contact), sem publicar antes. Não acesse dados de outras pessoas nem derrube o serviço para provar."
        ]
      },
      {
        h: "7. Revisão",
        p: [
          "Esta política é revista uma vez por ano e depois de qualquer incidente relevante."
        ]
      }
    ]
  }
];

export const docLegal = (slug: string) => LEGAL.find((d) => d.slug === slug);
