# Desafio técnico — Roteamento de ordens

- [Contexto](#contexto)
- [O que fornecemos](#o-que-fornecemos)
- [Como começar](#como-começar)
- [O que construir](#o-que-construir)
- [Contrato da API](#contrato-da-api)
- [Entrega](#entrega)
- [Regras e o mundo real](#regras-e-o-mundo-real)
- [APIs dos serviços fornecidos](#apis-dos-serviços-fornecidos)
  - [Parceiros e API keys](#parceiros-e-api-keys)
  - [broker](#broker)
  - [assets](#assets)
  - [pubsub](#pubsub)

## Contexto

Você vai construir o serviço que recebe ordens de compra e venda de ações de plataformas parceiras e as repassa para execução em corretoras (brokers).

Os parceiros são plataformas que atendem clientes finais. Eles enviam ordens em nome desses clientes e acompanham o andamento pelo nosso serviço. A execução de fato acontece no broker, que é um serviço de terceiro.

```mermaid
flowchart LR
  CA["Cliente final"] --> PA["Parceiro A<br/>plataforma de investimento"]
  CB["Cliente final"] --> PB["Parceiro B<br/>plataforma de investimento"]
  PA -->|"envia ordens e<br/>consulta o status"| SVC["Seu serviço<br/>recebe, valida, roteia<br/>e acompanha as ordens"]
  PB -->|"envia ordens e<br/>consulta o status"| SVC
  SVC -->|"envia e acompanha<br/>a execução"| BR["Broker<br/>corretora, serviço de terceiro"]
  BR --> BOLSA["Bolsa"]
  style SVC stroke-width:3px
```

## O que fornecemos

Um `docker-compose.yml` sobe três serviços de terceiros, cada um com sua documentação de API:

| Serviço | Papel |
| --- | --- |
| `broker` | Executa ordens de compra e venda de ações |
| `assets` | Fornece a lista de ativos negociáveis e o status de cada um |
| `pubsub` | Tópico onde são publicadas as mudanças na lista de ativos. Subscription por pull e ack via HTTP |

**Hoje usamos um único broker, mas existem outros no mercado.**

**Stack:** a solução deve ser escrita em **TypeScript com Node.js** e usar como banco o **Postgres** que o compose já inclui. Frameworks e bibliotecas são livres; explique as escolhas no README. Se precisar de outros serviços de infraestrutura, como um cache ou uma fila, acrescente-os ao compose: eles têm de subir junto com `docker compose up`.

## Como começar

Clone este repositório e, na raiz, suba tudo com:

```bash
git clone https://github.com/Nash-DTVM-public/desafio-order-routing.git
cd desafio-order-routing
docker compose up --build
```

As imagens de `broker`, `assets` e `pubsub` (versão `1.0.0`) são baixadas do GitHub Container Registry. Precisa de Docker com Compose v2.

A sua solução entra no mesmo `docker-compose.yml`, no serviço `solution`, que builda a pasta [`solution/`](solution). Coloque ali o código e o seu `Dockerfile` (veja [`solution/README.md`](solution/README.md)). O serviço recebe por variável de ambiente `PORT`, `DATABASE_URL`, `PARTNERS_FILE`, `BROKER_URL`, `ASSETS_URL` e `PUBSUB_URL`, e só sobe depois que Postgres, `broker`, `assets` e `pubsub` estiverem saudáveis. Você pode editar o serviço `solution` à vontade, por exemplo para acrescentar um cache ou uma fila.

Só a porta `8080` da sua solução é publicada no host (`http://localhost:8080`). `broker`, `assets`, `pubsub` e o Postgres ficam acessíveis apenas dentro da rede do compose, pelo nome do serviço (ex.: `http://broker:8080`). Quem precisar chamá-los do host pode usar `docker compose exec` ou publicar uma porta no seu próprio compose.

O arquivo [`partners.json`](partners.json) fica na raiz do repositório e é montado, somente leitura, em `/config/partners.json` no contêiner da solução (variável `PARTNERS_FILE`). O conteúdo é o mesmo descrito em [Parceiros e API keys](#parceiros-e-api-keys).

Para conferir que a solução sobe e aceita uma ordem, rode com ela no ar:

```bash
scripts/smoke.sh                         # padrão: http://localhost:8080
scripts/smoke.sh http://localhost:8080   # ou informe outra URL base
```

O script usa só `bash` e `curl`. Ele chama `GET /health` (espera `200`) e envia um `POST /orders` com a key `ak_test_a_rw_01` e uma `Idempotency-Key` (espera `202` com `id`). Termina com código `0` se passou e `1` se falhou, indicando o passo. É só um teste de fumaça: não cobre todo o contrato.

## O que construir

Uma API HTTP com três endpoints. Todos exigem a API key do parceiro no header X-Api-Key.

| Endpoint | O que faz |
| --- | --- |
| `POST /orders` | Recebe uma ordem: cliente, ativo (código, ex.: `PETR4`), lado (compra ou venda) e quantidade. Todas as ordens são a mercado |
| `GET /orders/{id}` | Retorna a ordem, seu status e as execuções: quantidade e preço de cada uma |
| `GET /orders?status={status}` | Lista as ordens do parceiro no status informado (obrigatório), da mais recente para a mais antiga. Um parceiro pode ter muitas ordens: centenas de milhares |

## Contrato da API

Vamos rodar testes automáticos contra a sua solução, então o contrato abaixo é obrigatório. Campos extras são livres. Valores em dinheiro trafegam em **centavos, como inteiros** (R$ 10,00 = `1000`). Você escolhe a representação no JSON (número ou string) e o tipo interno; justifique no README.

```json
POST /orders
X-Api-Key: ak_test_a_rw_01
Idempotency-Key: 5f0c2a8e-91d4-4b7a-8c3e-1a2b3c4d5e6f
{ "client_id": "c-123", "symbol": "PETR4", "side": "BUY", "quantity": 1000 }

202 Accepted
{ "id": "ord-7a1", "status": "PENDING" }

GET /orders/ord-7a1
200 OK
{
  "id": "ord-7a1", "client_id": "c-123", "symbol": "PETR4", "side": "BUY",
  "quantity": 1000, "filled_quantity": 500, "executed_amount_cents": 1923700,
  "status": "PARTIALLY_FILLED", "created_at": "2026-11-27T13:02:10Z",
  "executions": [
    { "id": "exe-01", "quantity": 300, "price_cents": 3847, "executed_at": "2026-11-27T13:02:11Z" },
    { "id": "exe-02", "quantity": 200, "price_cents": 3848, "executed_at": "2026-11-27T13:02:12Z" }
  ]
}

GET /orders?status=PENDING&limit=50&page_token=<token>
200 OK
{ "orders": [ ... ], "next_page_token": "<token>" }
```

- `client_id`: identificador do cliente, único dentro do parceiro.
- `side`: `BUY` ou `SELL`. `quantity`: inteiro maior que zero.
- `Idempotency-Key`: obrigatório no `POST`. O mesmo request repetido com a mesma key devolve a mesma resposta da primeira vez: mesmo status (`202 Accepted`) e mesmo corpo. A mesma key com corpo diferente devolve `409 Conflict`.
- `status`: `PENDING`, `PARTIALLY_FILLED`, `FILLED` ou `REJECTED`. `price_cents` = preço de cada execução em centavos; `executed_amount_cents` = soma de quantidade × `price_cents` das execuções.
- Listagem: `status` obrigatório, `limit` até 100 (padrão 50), da mais recente para a mais antiga. `page_token` é opaco; sem `next_page_token` na resposta, acabou.
- Erros: corpo `{ "code": "...", "message": "..." }`.

| HTTP | `code` | Quando |
| --- | --- | --- |
| `400` | `INVALID_REQUEST` | Corpo ou parâmetros inválidos |
| `401` | `UNAUTHORIZED` | X-Api-Key ausente ou desconhecida |
| `403` | `FORBIDDEN` | API key sem o scope necessário |
| `404` | `NOT_FOUND` | Ordem não encontrada |
| `409` | `IDEMPOTENCY_CONFLICT` | Mesma `Idempotency-Key` com corpo diferente |
| `422` | `INSUFFICIENT_POSITION` | Venda acima do saldo disponível |
| `422` | `ASSET_NOT_TRADABLE` | Ativo inexistente ou suspenso |

## Entrega

A solução sobe com `docker compose up` e responde em `http://localhost:8080`. `GET /health` devolve `200` quando o serviço está pronto para receber ordens e não exige API key. O README explica como rodar, as decisões tomadas e os trade-offs.

Se não der tempo de fazer tudo, priorize e explique no README o que ficou de fora e por quê.

**Prazo:** 7 dias corridos.

**Como enviar:** crie um repositório **privado** no GitHub com a solução, com o histórico de commits, e, dentro do prazo, convide como colaborador o usuário do GitHub indicado no e-mail do desafio. Não publique a solução em repositório público.

## Regras e o mundo real

O serviço vai rodar em produção, com dinheiro de clientes. Algumas coisas que sabemos sobre esse ambiente:

- Um cliente só pode vender ações que tem. A posição deve refletir as ordens já executadas e as que ainda estão em andamento. Todo cliente começa sem ações. A posição num ativo é a soma das compras executadas menos as vendas executadas; partes já executadas de uma ordem em andamento contam. O saldo disponível para venda desconta as vendas em andamento. Uma venda acima do saldo disponível é recusada inteira; o serviço nunca reduz a quantidade pedida. Não há controle de saldo em dinheiro.
- Um mesmo cliente pode ter várias ordens chegando ao mesmo tempo.
- Os parceiros não recebem notificações. Eles consultam o status das ordens.
- Quando não recebem resposta, os parceiros reenviam o mesmo request.
- Os parceiros são concorrentes entre si. Nenhuma informação de um pode chegar a outro.
- O broker pode rejeitar uma ordem ou executá-la em partes.
- Se o broker recusar o envio de uma ordem com um erro permanente (`4xx`, exceto `429`), repetir não adianta: a ordem passa a `REJECTED` e, numa venda, a quantidade reservada volta a ficar disponível.
- O broker é um serviço de terceiro e pode apresentar instabilidade. Também limita o número de requests por minuto.
- Os dados do broker podem vir inconsistentes por um tempo. Uma ordem com problema não pode atrasar as outras.
- Os valores executados são conferidos com o extrato do broker, ao centavo.
- O serviço pode ser reiniciado a qualquer momento. Nenhuma ordem pode ser perdida nem executada em duplicidade.
- Só podem ser negociados ativos listados e não suspensos. A lista muda ao longo do dia: ativos são listados, suspensos e reativados.
- As mudanças na lista de ativos são publicadas num topic, com entrega at-least-once.
- O serviço `assets` é lento e pode ficar fora do ar. **Isso não pode impedir o recebimento de ordens.**

## APIs dos serviços fornecidos

Todos os serviços falam JSON sobre HTTP. Dentro do compose, cada um responde pelo nome do serviço (ex.: `http://broker`). Campos em `snake_case` e datas em ISO 8601 (UTC).

### Parceiros e API keys

O arquivo `partners.json`, montado no compose, lista os parceiros e suas API keys. Toda request à sua API traz a key no header `X-Api-Key`.

```json
{
  "partners": [
    { "id": "partner-a", "api_keys": [
        { "key": "ak_test_a_rw_01", "scopes": ["orders:read", "orders:write"] },
        { "key": "ak_test_a_ro_01", "scopes": ["orders:read"] } ] },
    { "id": "partner-b", "api_keys": [
        { "key": "ak_test_b_rw_01", "scopes": ["orders:read", "orders:write"] } ] }
  ]
}
```

- `orders:read` permite consultar ordens; `orders:write` permite enviá-las.
- Um parceiro pode ter mais de uma key.

### broker

| Endpoint | O que faz |
| --- | --- |
| `POST /orders` | Envia uma ordem a mercado. A execução é assíncrona: a resposta traz o id e o status inicial |
| `GET /orders/{id}` | Retorna a ordem, o status e as execuções |
| `GET /orders?ids={id1},{id2},...` | Retorna várias ordens numa chamada (até 100 ids) |

```json
POST /orders
Idempotency-Key: 7c1e9a52-3b0f-4d8e-9a61-2f4b8c0d1e37
{ "symbol": "PETR4", "side": "BUY", "quantity": 300 }

202 Accepted
{ "id": "brk-81f3", "status": "PENDING" }

GET /orders/brk-81f3
200 OK
{
  "id": "brk-81f3", "symbol": "PETR4", "side": "BUY",
  "quantity": 300, "filled_quantity": 200, "status": "PARTIALLY_FILLED",
  "executions": [
    { "id": "exe-01", "quantity": 100, "price": 38.47, "executed_at": "2026-11-27T13:02:11Z" },
    { "id": "exe-02", "quantity": 100, "price": 38.49, "executed_at": "2026-11-27T13:02:12Z" }
  ]
}
```

**`side`**: o lado da ordem.

| Valor | Significado |
| --- | --- |
| `BUY` | Compra: o cliente adquire `quantity` ações do ativo |
| `SELL` | Venda: o cliente vende `quantity` ações do ativo. O broker não verifica se o cliente tem as ações |

`quantity` é um inteiro maior que zero, em unidades de ação.

**`status`**: o ciclo de vida da ordem no broker. Ele só avança, nunca volta: `PENDING` → `PARTIALLY_FILLED` → `FILLED`, e de `PENDING` ou `PARTIALLY_FILLED` pode ir para `REJECTED`.

| Status | Significado | Final? |
| --- | --- | --- |
| `PENDING` | Recebida pelo broker, nenhuma execução ainda | Não |
| `PARTIALLY_FILLED` | Parte da quantidade foi executada (`filled_quantity` < `quantity`). Pode receber novas execuções | Não |
| `FILLED` | Toda a quantidade foi executada (`filled_quantity` = `quantity`) | Sim |
| `REJECTED` | O broker recusou a ordem ou o que faltava dela. `rejection_reason` traz o motivo em texto. Se houve execuções antes, elas valem; o restante não será executado | Sim |

Exemplo: compra a mercado de 1.000 PETR4. As ofertas de venda disponíveis não cobrem tudo de uma vez, então a ordem é executada em três partes. Assim fica a ordem em `GET /orders/{id}` ao longo do tempo:

| Momento | Execução nova | `status` | `filled_quantity` |
| --- | --- | --- | --- |
| t0 | (nenhuma) | `PENDING` | 0 |
| t1 | 300 a R$ 38,47 | `PARTIALLY_FILLED` | 300 |
| t2 | 200 a R$ 38,48 | `PARTIALLY_FILLED` | 500 |
| t3 | 500 a R$ 38,50 | `FILLED` | 1.000 |

Cada consulta devolve todas as execuções da ordem até aquele momento, não só as novas. Cada execução tem um `id` único e nunca muda depois de criada.

- `Idempotency-Key` (opcional): repetir o `POST` com a mesma key e o mesmo corpo devolve a ordem já criada (`200 OK`), sem criar outra. Mesma key com corpo diferente: `409 Conflict`.
- Limite de requests por minuto: ao estourar, `429 Too Many Requests` com header `Retry-After` (segundos).
- Erros: `400` (corpo inválido), `404` (ordem não encontrada), `5xx` (falha do broker).

### assets

| Endpoint | O que faz |
| --- | --- |
| `GET /assets?limit={n}&offset={n}` | Lista todos os ativos com o estado atual, ordenados por symbol, paginado (`limit` até 500) |
| `GET /assets/{symbol}` | Retorna um ativo |

```json
GET /assets?limit=2&offset=0
200 OK
{
  "assets": [
    { "symbol": "PETR4", "status": "ACTIVE", "version": 3, "updated_at": "2026-11-27T12:40:00Z" },
    { "symbol": "VALE3", "status": "SUSPENDED", "version": 7, "updated_at": "2026-11-27T11:15:09Z" }
  ]
}
```

- `status`: `ACTIVE` ou `SUSPENDED`.
- `version`: contador por ativo, aumenta a cada mudança de estado.
- Página com menos itens que `limit` = última página.
- Erros: `404` (ativo não encontrado), `5xx`.

### pubsub

O topic `assets` publica as mudanças de estado dos ativos. Durante o ciclo de vida de um ativo, ele pode estar ou não listado na bolsa para negociação. Essa mudança será publicada no tópico assets do pubsub.

| Endpoint | O que faz |
| --- | --- |
| `POST /subscriptions` | Cria uma subscription num topic. Se já existir com o mesmo nome, devolve a existente |
| `POST /subscriptions/{name}/pull` | Busca mensagens pendentes. Espera até `wait_seconds` (máx. 20) se não houver nenhuma |
| `POST /subscriptions/{name}/ack` | Confirma o processamento das mensagens |

```json
POST /subscriptions
{ "name": "orders-service", "topic": "assets" }
201 Created  (ou 200 OK se já existia)

POST /subscriptions/orders-service/pull
{ "max_messages": 100, "wait_seconds": 10 }
200 OK
{
  "messages": [
    {
      "ack_id": "ack-5d21", "message_id": "msg-9f2", "published_at": "2026-11-27T13:05:00Z",
      "data": { "type": "asset.suspended", "symbol": "PETR4", "version": 4, "occurred_at": "2026-11-27T13:04:59Z" }
    }
  ]
}

POST /subscriptions/orders-service/ack
{ "ack_ids": ["ack-5d21"] }
204 No Content
```

- **Subscription:** recebe uma cópia de cada mensagem publicada no topic **depois** de ser criada. Não expira e guarda as mensagens até receberem ack.
- **Mensagem:** `message_id` é único e se mantém entre entregas. Cada entrega traz um `ack_id` novo.
- **Pull:** devolve até `max_messages` (máx. 100). Sem mensagens pendentes, espera até `wait_seconds` e responde com lista vazia.
- **Ack deadline:** uma mensagem entregue fica reservada por 30 s. Sem ack nesse prazo, volta a ser entregue, com `ack_id` novo. Um ack enviado depois do prazo é aceito (`204`), mas não tem efeito.
- **Várias instâncias** na mesma subscription dividem as mensagens: cada mensagem vai para uma delas.
- **Eventos:** `asset.listed`, `asset.suspended` e `asset.reactivated`. Campos obrigatórios: `type`, `symbol`, `version` (inteiro) e `occurred_at`. `version` é a mesma do serviço `assets`.
- **Erros:** `404` (subscription ou topic não encontrado), `5xx`.

| Garantia |  |
| --- | --- |
| Toda mensagem é entregue ao menos uma vez | Sim |
| Cada mensagem é entregue exatamente uma vez | Não: pode chegar repetida |
| Mensagens chegam na ordem de publicação, mesmo para o mesmo ativo | Não |
| Subscription recebe mensagens publicadas antes de ser criada | Não |
| Dead letter queue | Não há |
