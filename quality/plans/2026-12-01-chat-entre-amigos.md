# Plano de implementação do chat entre amigos

> Execute as tarefas com `superpowers:subagent-driven-development` ou `superpowers:executing-plans`, conforme o método escolhido e as regras do `AGENTS.md`.

**Objetivo** — Permitir que dois amigos conversem por texto para combinar partidas ou falar sobre jogos.

**Navegação** — **Chat** e **Convites** são destinos separados na barra inferior. O ícone **Amigos**, no canto superior direito da barra de título principal, abre a tela de amizades e solicitações existente.

**Tecnologias** — Flutter, Spring Boot, Spring Security, PostgreSQL e Flyway. Reutilizar os executores `flutter_test`, JUnit e MockMvc.

**Dependência** — Reutilizar `InvitesScreen` do [plano de Convites e Perfil](2026-12-01-convites-e-perfil.md). Se os planos forem executados juntos, integrar a barra uma vez, já com Chat e o atalho superior de Amigos. Se Convites e Perfil forem entregues primeiro, trocar a aba Amigos por Chat ao integrar o chat.

## Navegação e recorte

```text
Barra superior                                      [Amigos]

Avaliar   ·   Em comum   ·   Chat   ·   Convites   ·   Perfil
```

- Em **Chat**, listar as conversas que já têm mensagens, com nome do amigo, trecho da última mensagem e horário. Cada conversa abre uma tela própria e o botão voltar retorna à origem.
- O ícone **Amigos** aparece no topo das cinco abas e tem rótulo acessível e dica de toque. Ele abre **Amigos** em uma rota própria. Voltar retorna à aba de origem, preservando sua seleção.
- Em **Amigos**, adicionar **Conversar** ao detalhe de uma amizade aceita, junto dos jogos em comum. Essa ação abre a conversa mesmo quando ainda está vazia. Em **Chat** sem mensagens, mostrar **Ver amigos**, que abre a mesma rota do ícone superior.
- Em **Convites**, manter Recebidos, Enviados e as ações de resposta. Iniciar um convite continua sendo uma ação disponível no detalhe de um jogo em comum.
- **Amigos** reúne amizades e solicitações. **Perfil** reúne conta, saída de sessão e avaliações próprias.
- A primeira versão oferece mensagens individuais em texto e atualização periódica enquanto a conversa estiver visível. Grupos, mídias, notificações, indicadores de digitação, confirmação de leitura e WebSocket ficam para outra etapa.

## Tarefas e dependências

| Tarefa | Frente | Dependência | Entrega | Relatório |
|---|---|---|---|---|
| [CH-B1](./2026-12-01-ch-b1.md) | Backend | — | Persistência, envio e leitura paginada entre amigos | [Relatório](../reports/2026-12-01-ch-b1.md) |
| [CH-B2](./2026-12-01-ch-b2.md) | Backend | B1 | Lista das conversas da conta autenticada | [Relatório](../reports/2026-12-01-ch-b2.md) |
| [CH-F1](./2026-12-01-ch-f1.md) | Frontend | B1 para integração | Tela da conversa, envio, recarga e histórico | [Relatório](../reports/2026-12-01-ch-f1.md) |
| [CH-F2](./2026-12-01-ch-f2.md) | Frontend | B2 para integração e F1 para abrir a conversa | Lista de conversas com acesso ao chat | [Relatório](../reports/2026-12-01-ch-f2.md) |
| [CH-F3](./2026-12-01-ch-f3.md) | Frontend | CH-F1, CH-F2, CP-F1 e CP-F2 | Chat e Convites na barra, Amigos no topo e atalho Conversar | [Relatório](../reports/2026-12-01-ch-f3.md) |
| [CH-Q1](./2026-12-01-ch-q1.md) | QA, automação e revisão | F3 | Fluxo integrado e isolamento validados | [Relatório](../reports/2026-12-01-ch-q1.md) |

CH-F1 pode começar com respostas simuladas enquanto CH-B1 é implementada. CH-B2 e CH-F1 podem avançar em paralelo depois de CH-B1. CH-F3 requer as duas telas de chat, Convites e Perfil. Em entregas separadas, CH-F3 parte da navegação integrada por CP-F3.

## B1 — Persistir, enviar e ler mensagens

**Arquivos** — Criar `ChatController.java`, `ChatService.java`, `ChatMessage.java`, `ChatMessageRepository.java`, DTOs de envio e resposta nas pastas correspondentes de `backend/src/main/java/com/gamematch/backend/` e migração Flyway na próxima versão disponível em `backend/src/main/resources/db/migration/`. Usar `CurrentUserService` e `FriendshipRepository` existentes. Cobrir o fluxo com testes MockMvc e integração em PostgreSQL isolado.

**Contratos**

- `POST /chat/with/{friendId}/messages` recebe `{clientMessageId, text}` e retorna `201` com `{id, senderId, text, sentAt}` no primeiro envio. Repetir o mesmo envio retorna `200` com a mensagem já armazenada. Reusar a chave com destinatário ou texto diferente retorna `409`.
- `GET /chat/with/{friendId}/messages?beforeId=…` retorna `200` com `{messages, nextBeforeId}`. Cada página tem até 50 mensagens, do ID maior para o menor. Sem cursor, retorna a página mais nova. `nextBeforeId` é nulo quando não há mais histórico.
- Em cada leitura e envio, obter a conta do token e exigir amizade aceita com a pessoa indicada. Requisição anônima recebe `401`. Conta autenticada sem amizade aceita recebe `403`, inclusive se a relação deixar de estar aceita. IDs de mensagens retornados pertencem somente ao par consultado, inclusive ao usar um cursor fornecido pelo cliente.

- [ ] Escrever testes de autorização para conta anônima, amizade pendente ou revogada e tentativa de acesso por uma terceira conta. Escrever testes para entrada inválida, paginação, reenvio após resposta perdida e reenvios simultâneos. Confirmar que falhas de autorização e validação não gravam mensagens.
- [ ] Criar tabela `chat_messages` com ID, remetente e destinatário ligados à tabela de usuários, UUID de envio do cliente, texto e horário UTC gerado pelo servidor. Usar unicidade em `(sender_id, client_message_id)` e índices para consulta por par e ID. Validar UUID e texto após remover espaços nas extremidades, aceitando de 1 a 2.000 caracteres. Usar a unicidade do banco no tratamento de envios concorrentes.
- [ ] Implementar os dois endpoints com DTOs próprios. Uma conversa vazia não cria registro. Selecionar mensagens do par nas duas direções. No teste de isolamento, usar também um cenário em que A é amigo de B e de C, para verificar que consultar A/C jamais retorna mensagens de A/B.
- [ ] Executar os testes direcionados em `game_match_test` e registrar os resultados, incluindo reenvio simultâneo e rejeição sem efeitos de escrita.

## B2 — Listar conversas

**Arquivos** — `ChatController.java`, `ChatService.java`, `ChatMessageRepository.java` e novo DTO `ChatConversationResponse.java`. Ampliar os testes de integração de B1.

**Contrato** — `GET /chat/conversations` retorna `200` com uma lista de `{friendId, friendName, lastMessage: {id, senderId, text, sentAt}}`, da mensagem mais recente para a mais antiga, com desempate pelo ID. Incluir somente pares com amizade aceita e pelo menos uma mensagem.

- [ ] Testar lista vazia, uma conversa por amigo, prévia atualizada em ambas as direções, ordenação estável, amizade sem mensagens e remoção da conversa da lista quando a amizade perder o estado aceito.
- [ ] Consultar a última mensagem de cada par que inclui a conta autenticada. Projetar o resumo para a lista sem carregar o histórico de cada amigo.
- [ ] Executar os testes direcionados e confirmar que nomes e trechos da conta A não aparecem na lista da conta C.

## F1 — Implementar a tela da conversa

**Arquivos** — Criar `frontend/lib/data/services/chat_service.dart`, modelos de mensagem e página em `frontend/lib/data/models/`, `frontend/lib/features/chat/screens/chat_screen.dart` e `frontend/test/chat_screen_test.dart`. Incluir os contratos do cliente em `frontend/test/service_contract_test.dart`.

- [ ] Testar conversa vazia, envio, falha recuperável, histórico paginado, reconciliação de mensagens sem duplicatas, recusa `403` e interrupção da atualização quando a tela deixar de estar visível.
- [ ] Implementar `ChatScreen` com ID e nome do amigo, histórico, campo de texto e botão **Enviar**. Tratar a mensagem como texto simples. Em falha de rede, manter o texto e o identificador do envio até a pessoa tentar de novo ou editar o texto. Durante a requisição, impedir um segundo envio para a mesma mensagem.
- [ ] Buscar a página mais nova ao abrir e a cada cinco segundos com a conversa visível e o app em primeiro plano, com no máximo uma atualização periódica em andamento. Mesclar pelo ID, manter o histórico carregado e buscar páginas adicionais se a nova página não alcançar o histórico já exibido. Usar o cursor para carregar mensagens anteriores sem deslocar o ponto de leitura. Em `403`, limpar a conversa visível e desativar envio e atualização.
- [ ] Executar `flutter test --no-pub test/chat_screen_test.dart test/service_contract_test.dart` em `frontend/`, com o acesso ao cache do SDK descrito no plano de testes do projeto.

## F2 — Implementar a lista de conversas

**Arquivos** — Criar `frontend/lib/features/chat/screens/conversations_screen.dart` e `frontend/test/conversations_screen_test.dart`. Usar `ChatService` e `ChatScreen` da F1.

- [ ] Testar carregamento, estado vazio com **Ver amigos**, falha com nova tentativa, abertura da conversa correta e atualização da prévia ao voltar de uma conversa.
- [ ] Renderizar os resumos de `GET /chat/conversations`, com prévia de uma linha e horário local. Atualizar ao abrir a lista, retornar de uma conversa ou solicitar recarga manual.
- [ ] Executar `flutter test --no-pub test/conversations_screen_test.dart` em `frontend/`.

## F3 — Integrar Chat, Convites e o atalho Amigos

**Arquivos** — Ajustar `frontend/lib/features/navegation/widgets/main_navegation.dart`, `frontend/lib/features/swipe/screens/swipe_screen.dart` e `frontend/lib/features/friends/screens/friends_screen.dart`, com extensões nos testes de navegação, Avaliar e Amigos.

- [ ] Testar os cinco destinos na barra e acesso direto a Chat e Convites. Testar a ação superior **Amigos** em cada aba, **Ver amigos** no Chat vazio, o atalho de Avaliar que hoje aponta para Amigos, **Conversar** no detalhe e retorno à tela de origem. Testar troca de sessão sem reapresentar dados da conta anterior.
- [ ] Usar `ConversationsScreen` como destino Chat e `InvitesScreen` como destino Convites. Manter o envio de convite em Jogos em comum. Abrir a mesma rota de `FriendsScreen` pelo ícone superior, pelo atalho de Avaliar e por **Ver amigos**. Usar o mesmo `ChatScreen` para a lista de conversas e o detalhe do amigo, com estado próprio por conta e amigo.
- [ ] Rodar os testes direcionados de navegação, amigos, convites e chat. Conferir rótulos e área de toque em tela Android estreita.

## Q1 — Verificar e revisar a entrega

- [ ] Com A e B como amigos, abrir pelo detalhe do amigo, trocar mensagens, retornar à lista e conferir prévia e horário. Entrar como C e verificar ausência da conversa e recusa no acesso direto à API. Usar contas e dados de teste isolados.
- [ ] Simular perda de conexão depois de o servidor gravar, tentar novamente e confirmar uma única mensagem. Verificar histórico com mais de uma página, troca rápida de abas e pausa da atualização ao sair da conversa. Conferir acesso direto a Convites e acesso a amizades e solicitações pelo topo.
- [ ] Rodar `./test.ps1` na raiz. Registrar os resultados em `quality/test-inventory.md` e atualizar o fluxo crítico em `quality/test-plan.md`.
- [ ] Acionar QA, Test Automation Engineer, Code Reviewer e AI-Generated Code Security Auditor. Revisar autorização por conta, perda de acesso quando a amizade deixa de estar aceita, isolamento após trocar de usuário e ausência de mensagens e tokens nos logs. Corrigir achados pertinentes e repetir as verificações afetadas.

## Complexidade, criticidade e reversão

**C3 (11/15)** — escopo 2, dificuldade 3, incerteza 1, risco técnico 3 e validação 2. A implementação reúne persistência de conteúdo privado, paginação, recuperação de envio e navegação.

**R3** — mensagens privadas e regras de acesso exigem validação de falhas e revisão independente de Segurança antes da integração. A perda de amizade esconde a conversa e bloqueia leitura e envio. A proposta conserva o histórico se a amizade voltar ao estado aceito.

Para reverter a exposição do recurso, restaurar a aba Amigos no lugar de Chat e retirar os pontos de entrada e as rotas de chat. Preservar a tabela e as mensagens existentes durante a reversão. Uma eventual exclusão de dados exige decisão própria.
