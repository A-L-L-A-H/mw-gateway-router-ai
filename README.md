# mw-gateway-router-ai

**Repository:** [`A-L-L-A-H/mw-gateway-router-ai`](https://github.com/A-L-L-A-H/mw-gateway-router-ai) · **Upstream:** [maximhq/bifrost](https://github.com/maximhq/bifrost) (Apache-2.0)

## What it is

A deployment of [Bifrost](https://github.com/maximhq/bifrost) as an AI gateway
and router: one OpenAI-compatible endpoint in front of every provider, with
weighted load balancing, fallbacks, budgets and virtual keys.

Bifrost is upstream software; this repository holds the Docker Compose
deployment, its configuration and the notes an operator needs. Nothing here
forks or patches Bifrost — the image is pulled from Docker Hub as it is.

What the gateway gives an agent:

- **One endpoint, every provider.** OpenAI, Anthropic, Google, Azure, Bedrock,
  Vertex and the rest, with 10,000+ models behind one API. Under 200µs of
  overhead at 5k RPS.
- **Routing that picks for you.** Weighted load balancing across providers,
  automatic fallbacks when one fails, and CEL-based routing rules that decide
  on the request's own attributes.
- **Governance.** Virtual keys carry their own budgets, rate limits, model
  allowlists and key restrictions.
- **MCP.** Bifrost is an MCP gateway too, so tools can be served and billed
  through the same place.

## Quick start

```bash
cp .env.example .env
./scripts/generate-secrets.sh   # fills the encryption key, password, setup token
./scripts/start.sh              # docker compose up -d, prints the URL
```

Paste your provider keys into `.env` first — `OPENAI_API_KEY`,
`ANTHROPIC_API_KEY`, `GEMINI_API_KEY` — otherwise the gateway has no provider
to route to.

Then open the dashboard:

```
http://127.0.0.1:8080
```

Sign in with the admin account from `.env`: `BIFROST_ADMIN_USERNAME` and
`BIFROST_ADMIN_PASSWORD`.

Or without the scripts:

```bash
cp .env.example .env
sed -i "s|^BIFROST_ENCRYPTION_KEY=.*|BIFROST_ENCRYPTION_KEY=$(openssl rand -hex 32)|" .env
sed -i "s|^BIFROST_ADMIN_PASSWORD=.*|BIFROST_ADMIN_PASSWORD=$(openssl rand -base64 24)|" .env
sed -i "s|^BIFROST_SETUP_TOKEN=.*|BIFROST_SETUP_TOKEN=$(openssl rand -hex 32)|" .env
docker compose up -d
```

## Client base URLs

| Client | Base URL |
| --- | --- |
| OpenAI | `http://<host>:8080/v1` |
| OpenAI (prefixed) | `http://<host>:8080/openai/v1` |
| Anthropic | `http://<host>:8080/anthropic/v1` |
| Gemini | `http://<host>:8080/genai/v1beta` |

The prefixed paths accept each provider's native request format and convert
it, so a client written against Anthropic's or Gemini's API keeps its shape:

```bash
curl -X POST http://127.0.0.1:8080/anthropic/v1/messages \
  -H "x-api-key: $VIRTUAL_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"anthropic/claude-sonnet-4-5","max_tokens":1024,
       "messages":[{"role":"user","content":"Hello"}]}'
```

## Model ids

Bifrost does not guess the provider. A model is named `provider/model`:

```
openai/gpt-4o-mini
anthropic/claude-sonnet-4-5
gemini/gemini-2.5-pro
```

A bare model name (`gpt-4o-mini`) is resolved through the Model Catalog when
the provider is unambiguous, and refused when it is not — the request comes
back with `could not auto resolve a provider for the request, please specify
a provider explicitly`.

`GET /v1/models` lists what the gateway can serve.

## Virtual keys

A virtual key is how a client identifies itself. It carries the budgets, the
rate limits, the allowed models and the provider keys it may use.

Send it in any of these headers:

| Header | Style |
| --- | --- |
| `x-bf-vk` | Bifrost's own |
| `Authorization: Bearer` | OpenAI |
| `x-api-key` | Anthropic |
| `x-goog-api-key` | Google Gemini |
| `api-key` | Azure OpenAI |

```bash
curl -X POST http://127.0.0.1:8080/v1/chat/completions \
  -H "x-bf-vk: sk-bf-..." \
  -H "Content-Type: application/json" \
  -d '{"model":"openai/gpt-4o-mini","messages":[{"role":"user","content":"Hello"}]}'
```

Without a key the request is refused with 401, once the governance plugin is
enabled with `is_vk_mandatory` (see `config.json.example`). A virtual key
without provider configurations blocks every provider — it is deny-by-default,
so the provider configs are what let it through.

Keys are created in the dashboard under **Virtual Keys**, or from the API:

```bash
curl -X POST http://127.0.0.1:8080/api/governance/virtual-keys \
  -H "Content-Type: application/json" \
  -d '{"name":"Laptop","provider_configs":[
        {"provider":"openai","allowed_models":["*"],"weight":1,"key_ids":["*"]}]}'
```

## Configuration

Two ways to configure Bifrost, and they combine:

**The dashboard** — the config store is SQLite in `/app/data/config.db`, so
everything set in the UI survives a restart.

**`config.json`** — a declarative document that seeds the database on first
boot. `config.json.example` is a working starting point: the admin account,
a virtual key, and the OpenAI, Anthropic and Gemini providers. `start.sh`
copies it to `config.json`, and the compose file mounts it:

```yaml
- ./config.json:/app/data/config.json:ro
```

The file is never overwritten by the entrypoint. A change to an entity in the
file overwrites the database copy of that entity; an unchanged entity keeps
the database version, so a change made in the dashboard survives.

Secrets stay out of the file: every credential is an `env.NAME` reference,
and the value lives in `.env`. That is what keeps the file safe to commit.

Set `config_store.enabled` to `false` to make the file the only source: the
configuration API then answers 503 and a change needs a restart.

## Settings

Every setting lives in `.env`:

| Variable | What it does |
| --- | --- |
| `BIFROST_ENCRYPTION_KEY` | **Required.** Protects the persisted configuration. Changing it makes stored credentials unreadable |
| `BIFROST_ADMIN_PASSWORD` | **Required.** The dashboard's admin password |
| `BIFROST_SETUP_TOKEN` | **Required.** The bootstrap secret for the first admin account. Never stored, never logged, and it stops mattering once the account exists |
| `BIFROST_ADMIN_USERNAME` | The dashboard's admin name |
| `BIFROST_BIND`, `BIFROST_PORT` | The host interface and port the gateway is published on |
| `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GEMINI_API_KEY` | The provider keys the config refers to |
| `BIFROST_IMAGE` | The image to run — pin a version for a reproducible deploy |
| `GOMEMLIMIT` | The Go runtime's soft memory target, about 90% of the container's memory limit |
| `LOG_LEVEL`, `LOG_STYLE` | The process log level and format |
| `BIFROST_VOLUME_NAME` | The name of the data volume |

## The first admin account

A fresh Bifrost has no password, and the dashboard and the admin API are
open to anyone who reaches the port.

`config.json.example` sets `governance.auth_config.is_enabled` to `true`, so
the admin account is there from the first start and there is no window in
which the instance is unprotected. The account is created once, from the
dashboard's **Workspace → Config → Security**, with the setup token pasted
into the **Setup token** field.

To create it over the API instead:

```bash
curl -X POST http://127.0.0.1:8080/api/session/setup \
  -H "Content-Type: application/json" \
  -H "X-Bifrost-Setup-Token: $BIFROST_SETUP_TOKEN" \
  -d '{"username":"admin","password":"<the admin password>"}'
```

The setup token is checked only when the first admin account is created. It
is never stored and never logged, and it stops mattering once the account
exists. The password is what the dashboard asks for afterwards.

## Storage

Everything Bifrost writes is under `/app/data`, in the `bifrost-data` volume:

| Path | Holds |
| --- | --- |
| `/app/data/config.json` | The configuration document, when one is mounted |
| `/app/data/config.db` | The SQLite config store: providers, keys, virtual keys, teams, customers |
| `/app/data/logs.db` | The SQLite log store: request logs, usage, latency |

A restart, or a new container on the same volume, keeps everything. Rename
`BIFROST_VOLUME_NAME` to run two deployments side by side.

SQLite belongs to one Bifrost process. For several instances, or for a
deployment on ephemeral compute, use PostgreSQL 16 or later for both stores:

```json
{
  "config_store": {"enabled": true, "type": "postgres", "config": {"host": "db", "port": 5432, "database": "bifrost", "user": "bifrost", "password": "env.PG_PASSWORD", "ssl_mode": "require"}},
  "logs_store": {"enabled": true, "type": "postgres", "config": {"host": "db", "port": 5432, "database": "bifrost", "user": "bifrost", "password": "env.PG_PASSWORD", "ssl_mode": "require"}}
}
```

The database must be UTF8, and the role needs to own the database or the
schema. With both stores on PostgreSQL, the `/app/data` volume is no longer
needed for the databases.

## Updates

```bash
docker compose pull
docker compose up -d
```

Bifrost releases regularly. Pin a version in `BIFROST_IMAGE` for a deploy
that does not change under you.

## Deployment platforms

**Coolify** — build pack "Docker Compose", compose file `docker-compose.yml`.
Set the three secrets in the environment panel. The image is pulled from
Docker Hub, so nothing is built.

**Dockge / Portainer** — import `docker-compose.yml` and set the same
variables.

**Plain Docker** — the compose file is the whole deployment; `docker compose
up -d` is enough.

## Notes

- The image runs as `appuser` (uid 1000). A bind-mounted `./data` needs to be
  writable by that uid; the named volume needs nothing.
- The entrypoint repairs the ownership of `/app/data` when it can, and starts
  without complaint when it cannot.
- A provider whose key is empty is still configured, and the log says so:
  `no valid keys found for provider openai`. The gateway starts and the
  dashboard works; only that provider's models are missing. Set the key in
  `.env` and restart.
- A virtual key with no provider configurations blocks every provider — it is
  deny-by-default. A request with such a key is refused with
  `no keys found that support model: ...`, not with a 401, so a 401 means the
  key itself is wrong.
- A reverse proxy in front must forward streaming responses without buffering
  them, allow long-lived requests, and preserve the host and forwarded
  protocol headers.
- Over the internet, prefer a VPN to opening the port. A reverse proxy in
  front of it is the network too: its clients need a virtual key like any
  other client's.
- The health endpoint is `GET /health` on the same port. It is always
  whitelisted, so it answers without a key.
- Bifrost ships its own `HEALTHCHECK`, so `docker ps` shows the container's
  health and Compose can wait on it with `depends_on: condition:
  service_healthy`.

## License

MIT. See [LICENSE](LICENSE).

Bifrost itself is Apache-2.0, © Maxim — [maximhq/bifrost](https://github.com/maximhq/bifrost).
