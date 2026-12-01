# Plano de implementação de Convites e Perfil

> Execute as tarefas com `superpowers:subagent-driven-development` ou `superpowers:executing-plans`, conforme o método escolhido e as regras do `AGENTS.md`. As caixas abaixo registram tarefas futuras.

**Objetivo** — Dar acesso direto a convites para jogar e aos jogos avaliados pela própria conta.

**Arquitetura** — Extrair a interface de convites de `GamesScreen` e preservar seus contratos HTTP. Reaproveitar o conteúdo do histórico no Perfil, alimentado por uma consulta autenticada que já devolve título e capa. Integrar as duas telas na navegação principal depois de validar cada uma isoladamente.

**Tecnologias** — Flutter, Spring Boot, Spring Security, JPA, PostgreSQL, `flutter_test`, JUnit e MockMvc.

## Escopo e critérios de aceite

- Barra inferior com **Avaliar · Jogos em comum · Amigos · Convites · Perfil**, ícones distintos, destaque para a seleção e rótulos acessíveis. Usar **Em comum** como rótulo compacto se necessário, mantendo **Jogos em comum** como título da tela e nome acessível.
- **Jogos em comum** conserva a lista de jogos compatíveis, amigos interessados, envio de convite e indicação do estado do convite. **Amigos** conserva as solicitações de amizade.
- **Convites** abre em **Recebidos**, com acesso a **Enviados**. Cada item mostra jogo, outra pessoa e estado. Somente recebidos pendentes oferecem **Aceitar** e **Recusar**.
- **Perfil** é privado e mostra o nome de usuário, a ação **Sair** e **Meus jogos**. Os filtros **Todos**, **Favoritos**, **Curtidos** e **Descartados** mostram uma entrada por jogo, com título, capa e avaliação em português.
- A proposta inicial usa filtros locais e atualização ao reabrir a tela ou solicitar recarga. Chat, notificações, perfil público, edição de conta e alteração de avaliações pelo Perfil ficam fora deste recorte.
- Mudanças locais existentes em Avaliar e no ícone Android devem ser preservadas. Usar os executores atuais e o banco `game_match_test` na validação.

## Recorte e ordem

| Tarefa | Frente | Dependência | Entrega verificável | Relatório |
|---|---|---|---|---|
| [CP-B1](./2026-12-01-cp-b1.md) | Backend · Contrato de convites | — | Evidência de listagem por conta e resposta restrita ao destinatário | [Relatório](../reports/2026-12-01-cp-b1.md) |
| [CP-B2](./2026-12-01-cp-b2.md) | Backend · Consulta de jogos avaliados | — | `GET /ratings/me/games` privado com resumo dos jogos | [Relatório](../reports/2026-12-01-cp-b2.md) |
| [CP-F1](./2026-12-01-cp-f1.md) | Frontend · Tela de convites | Contrato atual, validado em B1 | Tela de recebidos e enviados reaproveitável | [Relatório](../reports/2026-12-01-cp-f1.md) |
| [CP-F2](./2026-12-01-cp-f2.md) | Frontend · Perfil | B2 para integração | Perfil com histórico filtrável e saída de sessão | [Relatório](../reports/2026-12-01-cp-f2.md) |
| [CP-F3](./2026-12-01-cp-f3.md) | Frontend · Navegação | F1 e F2 | Cinco destinos e remoção do acesso duplicado a Convites dentro de Jogos | [Relatório](../reports/2026-12-01-cp-f3.md) |
| [CP-Q1](./2026-12-01-cp-q1.md) | QA e revisão | F3 | Evidências do fluxo integrado com duas contas | [Relatório](../reports/2026-12-01-cp-q1.md) |

B1 e B2 podem avançar independentemente. F1 já tem o contrato necessário e pode avançar em paralelo com B1 e B2. F2 pode começar com respostas simuladas e integra com B2 antes de F3.

## B1 — Validar o contrato atual de convites

**Arquivos** — `backend/src/test/java/com/gamematch/backend/controller/PlayInviteControllerTest.java`, `backend/src/test/java/com/gamematch/backend/config/AuthorizationBoundaryTest.java` e, se faltar cobertura de persistência, `backend/src/test/java/com/gamematch/backend/integration/PostgresPersistenceIntegrationTest.java`.

- [ ] Conferir a cobertura de `GET /play-invites/{userId}/received`, `GET /play-invites/{userId}/sent`, `POST /play-invites?receiverId=…&gameId=…` e `PUT /play-invites/{inviteId}/accept|reject`. Completar apenas lacunas encontradas.
- [ ] Confirmar que as listas retornam os convites na direção correta e os campos consumidos por F1 (`id`, `senderId`, `senderName`, `receiverId`, `receiverName`, `gameId`, `gameTitle`, `gameImageUrl`, `status`). Confirmar `403` para conta alheia, `409` para nova resposta a convite resolvido e `409` para convite pendente duplicado. Verificar que as recusas não gravam alterações.
- [ ] Executar `./mvnw.cmd --batch-mode --no-transfer-progress '-Dtest=PlayInviteControllerTest,AuthorizationBoundaryTest,PostgresPersistenceIntegrationTest' test` em `backend/`, com `SPRING_DATASOURCE_URL=jdbc:postgresql://localhost:5432/game_match_test`. Registrar resultado e eventuais lacunas. A entrega pode ser concluída somente com evidências se a cobertura existente bastar.

## B2 — Consultar os jogos avaliados pela conta autenticada

**Arquivos** — `backend/src/main/java/com/gamematch/backend/controller/RatingController.java`, `backend/src/main/java/com/gamematch/backend/repository/RatingRepository.java` e novo `backend/src/main/java/com/gamematch/backend/dto/RatedGameResponse.java`. Testes em `AuthorizationBoundaryTest.java` e `PostgresPersistenceIntegrationTest.java` nos locais de B1.

**Contrato** — `GET /ratings/me/games` retorna `200` com uma lista de `{gameId, gameTitle, gameImageUrl, type}`. `type` é `LIKE`, `FAVORITE` ou `DISLIKE`. `gameImageUrl` pode ser nulo. Uma conta sem avaliações recebe `[]`. A rota extrai a conta de `CurrentUserService.requireUserId()` e exige autenticação.

- [ ] Escrever testes para `401` sem autenticação, retorno vazio, isolamento A/B, os três tipos e linhas duplicadas do mesmo jogo. Rodar primeiro e confirmar a falha esperada da rota nova.
- [ ] Adicionar `List<RatedGameResponse> getMyRatedGames()` ao controlador e `List<RatedGameResponse> findRatedGamesByUserId(Long userId)` ao repositório. Projetar os quatro campos em uma consulta com a tabela de jogos, sem buscar o catálogo inteiro nem consultar jogo por jogo.
- [ ] Para dados legados com duplicatas, usar a linha com maior `ratings.id` por par conta/jogo, sem editar os registros. Ordenar pelo maior ID em ordem decrescente para obter uma lista estável. Como o ID não é atualizado em uma reavaliação, a interface apresenta **Todos** sem prometer ordem de última edição.
- [ ] Reexecutar os testes direcionados de autorização e persistência no banco isolado, incluindo o contrato antigo `GET /ratings/user/{userId}`, ainda usado por Avaliar. Esta entrega é aditiva e dispensa migração de banco.

## F1 — Extrair a tela Convites

**Arquivos** — Criar `frontend/lib/features/invites/screens/invites_screen.dart` e `frontend/test/invites_screen_test.dart`. Modificar `frontend/lib/features/games/screens/games_screen.dart` e `frontend/test/games_screen_test.dart`. Reutilizar `frontend/lib/data/services/play_invite_service.dart`.

- [ ] Escrever testes de widget para abas Recebidos/Enviados, carregamento, vazio, nova tentativa após falha e ações por estado. Cobrir envio duplo de toque durante resposta, falha sem mudança de estado e `409` com recarga para mostrar a resposta já registrada.
- [ ] Implementar `const InvitesScreen({super.key})` com as chamadas atuais de `PlayInviteService`. Cada seção carrega seu próprio conteúdo e permite nova tentativa. Durante uma resposta, bloquear os dois botões daquele convite até a conclusão. Aplicar o estado devolvido pela API após sucesso e ignorar respostas quando a tela já tiver sido desmontada.
- [ ] Usar `InvitesScreen` provisoriamente no acesso existente de `GamesScreen`. Deixar em `GamesScreen` o envio e a consulta de recebidos/enviados usada para exibir o estado por amigo e jogo. Enquanto as duas telas estiverem aninhadas, usar `ValueChanged<Map<String, dynamic>>? onInviteUpdated` para atualizar o estado do jogo com a resposta confirmada. Testar o envio pelo detalhe, a indicação após resposta e a atualização da lista de Enviados ao reabri-la depois de enviar.
- [ ] Executar `flutter test --no-pub test/invites_screen_test.dart test/games_screen_test.dart` em `frontend/`, com o acesso ao cache do Flutter descrito no plano de testes do projeto.

## F2 — Criar Perfil e Meus jogos

**Arquivos** — Criar `frontend/lib/features/profile/screens/profile_screen.dart`, `frontend/lib/data/models/rated_game.dart` e `frontend/test/profile_screen_test.dart`. Reaproveitar a apresentação de `frontend/lib/features/history/screens/history_screen.dart`, acrescentar a leitura a `frontend/lib/data/services/rating_service.dart` e estender `frontend/test/service_contract_test.dart`.

- [ ] Escrever testes para os quatro filtros, nome de usuário, capa ausente, vazio geral, vazio por filtro, erro com nova tentativa e saída. No teste HTTP, confirmar `GET /ratings/me/games` com autenticação e somente uma requisição de dados para a lista.
- [ ] Implementar `Future<List<RatedGame>> getMyRatedGames()` em `RatingService` e `const ProfileScreen({super.key, required this.onLogout})` com `VoidCallback onLogout`. Usar `UserSession.username` na identificação. Migrar a apresentação do histórico para o Perfil e remover a tela antiga se a busca por usos continuar indicando que ela está sem rota.
- [ ] Mostrar **Todos** por padrão e filtrar localmente `FAVORITE`, `LIKE` e `DISLIKE`. Diferenciar lista vazia de falha de rede. Mostrar ícone de jogo se a capa estiver ausente ou falhar. Buscar dados ao montar o Perfil e permitir atualização manual.
- [ ] Executar `flutter test --no-pub test/profile_screen_test.dart test/service_contract_test.dart` em `frontend/`.

## F3 — Integrar as cinco abas

**Arquivos** — `frontend/lib/features/navegation/widgets/main_navegation.dart`, `frontend/lib/features/swipe/screens/swipe_screen.dart`, `frontend/lib/features/games/screens/games_screen.dart`; criar `frontend/test/main_navigation_test.dart` e estender os testes existentes dessas telas.

- [ ] Escrever testes de navegação para os cinco destinos, atalhos de conclusão de Avaliar, saída da conta com retorno ao login, rótulos em tela estreita e recarga ao voltar a Jogos, Convites ou Perfil. Cobrir a troca rápida de abas durante carregamento.
- [ ] Definir destinos com nomes, como `MainTab.rate`, `MainTab.sharedGames`, `MainTab.friends`, `MainTab.invites` e `MainTab.profile`. Substituir os índices numéricos dos atalhos de `SwipeScreen` por callbacks de `MainNavigation`, para trocar de aba na mesma navegação. Preservar os testes e o comportamento dos gestos em andamento no workspace.
- [ ] Usar a barra escura com destaque roxo, acionar o logout existente pelo Perfil e retirar a aba interna Convites de `GamesScreen` junto do callback provisório de F1. Manter envio e estado de convites no detalhe de um jogo. Buscar dados de novo ao reabrir os destinos que dependem de ações feitas em outra aba.
- [ ] Executar `flutter test --no-pub test/main_navigation_test.dart test/swipe_screen_test.dart test/games_screen_test.dart test/invites_screen_test.dart test/profile_screen_test.dart` em `frontend/`.

## Q1 — Validar a entrega integrada

- [ ] Com duas contas de teste e amizade aceita, avaliar um jogo, mudar o tipo da avaliação, conferir a entrada única no Perfil, encontrar o jogo em comum e enviar um convite. Na conta destinatária, conferir **Recebidos**, aceitar um convite e recusar outro. Voltar à conta remetente, conferir **Enviados** e o estado no detalhe do jogo.
- [ ] Verificar que sair e entrar como outra conta troca nome, avaliações e convites. Simular erro de catálogo/compatibilidade e confirmar que a aba Convites continua navegável. Verificar o layout em viewport Android estreito e registrar se houve teste em aparelho ou emulador.
- [ ] Rodar `./test.ps1` na raiz e registrar totais e eventuais bloqueios. Atualizar `quality/test-plan.md` e `quality/test-inventory.md` com a cobertura e evidência efetivamente obtidas.
- [ ] Acionar QA para os fluxos de usuário, Test Automation Engineer para a cobertura integrada do isolamento e das transições de convite, Code Reviewer para o diff e AI-Generated Code Security Auditor para a fronteira da nova rota privada. Corrigir e repetir as verificações afetadas antes de integrar.

## Complexidade, criticidade e reversão

**C3 (9/15)** — escopo 2, dificuldade técnica 2, incerteza 1, risco técnico 2 e validação 2. A mudança cruza navegação, estado entre abas e um contrato novo de leitura privada. Priorizar especialistas por domínio nas tarefas de implementação e respeitar as dependências acima.

**R3 em B2 e na validação do isolamento** — a nova rota lê avaliações privadas. Revisar de forma independente com Segurança e verificar sessão ausente, dados de outra conta e troca de sessão. A integração das abas e a extração da tela são R2 pelo risco de regressão funcional no envio, na resposta e nos atalhos existentes.

Organizar a execução em commits lógicos após conferir cada diff. Se a integração precisar ser revertida, desfazer primeiro os commits do cliente que consomem a rota nova. A consulta aditiva pode ser retirada depois, sem restaurar dados ou migrações. Preservar as alterações locais anteriores ao trabalho.
