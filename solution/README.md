# solution

É aqui que vai a sua solução: código-fonte e o `Dockerfile` que a constrói. O `docker-compose.yml` da raiz
builda esta pasta (`build: ./solution`) e publica a porta `8080` no host.

O `Dockerfile` atual é só um marcador e deve ser substituído. O contêiner recebe, por variável de ambiente:

| Variável | Valor |
| --- | --- |
| `PORT` | `8080` |
| `DATABASE_URL` | `postgres://desafio:dev_password@postgres:5432/desafio` |
| `PARTNERS_FILE` | `/config/partners.json` (arquivo `partners.json` da raiz, montado somente leitura) |
| `BROKER_URL` | `http://broker:8080` |
| `ASSETS_URL` | `http://assets:8080` |
| `PUBSUB_URL` | `http://pubsub:8080` |

Você pode ignorar essas variáveis e usar outra configuração, e pode usar outro banco desde que suba junto
com `docker compose up`.
