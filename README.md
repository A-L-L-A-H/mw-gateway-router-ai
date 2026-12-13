# mw-gateway-router-ai

**Repository:** [`A-L-L-A-H/mw-gateway-router-ai`](https://github.com/A-L-L-A-H/mw-gateway-router-ai) · **Upstream:** [yetone/magpie](https://github.com/yetone/magpie) (MIT)

## What it is

A deployment of [Magpie](https://github.com/yetone/magpie) as an AI gateway and
router: one container that pools subscription accounts, API keys and local
models behind a single endpoint, and picks the model for each request.

Magpie is upstream software; this repository holds the Docker Compose
deployment, its configuration and the notes an operator needs. Nothing here
forks or patches Magpie — the image is pulled from GHCR as it is.

What the gateway gives an agent:

- **One endpoint, four protocols.** OpenAI Chat, OpenAI Responses, Anthropic
  Messages and Gemini are all served, with streaming, tool calls and
  reasoning translated between them.
- **Routing that picks for you.** A routing group holds several models or
  providers behind one name, and a strategy decides which one answers:
  `smart` (the quota that renews soonest), `order` (the list, in turn),
  `rotate` (the next one each turn), `usage` (the least-used), `pace` (the
  weekly quota left per hour elapsed).
- **Failover.** When a quota runs out, the next account, provider or model
  takes over.
- **Accounting.** Tokens, cost, quotas, sessions and context usage are tracked.
- **Privacy masking.** Keys, tokens, e-mail addresses and financial details
  are replaced locally with stable placeholders before a request leaves the
  machine, and restored in the answer. If masking cannot run, the request is
  withheld rather than sent unprotected.

## Quick start

```bash
cp .env.example .env
./scripts/generate-web-key.sh --write   # sets MAGPIE_WEB_KEY
./scripts/start.sh                      # docker compose up -d, prints the URL
```

Or without the scripts:

```bash
cp .env.example .env
sed -i "s|^MAGPIE_WEB_KEY=.*|MAGPIE_WEB_KEY=$(openssl rand -hex 16)|" .env
docker compose up -d
```

Then open the URL the log prints:

```
http://127.0.0.1:3430/?k=<the-key>
```

The key in the URL is traded for a cookie and taken out of the address bar. A
page opened without it is turned away (401).

```bash
docker logs magpie
```

## Ports

| Port | What | Default binding |
| --- | --- | --- |
| `3425` | the gateway agents call | `127.0.0.1` |
| `3430` | the browser UI, which also answers the gateway's `/v1` routes | `127.0.0.1` |

Both are on the host's loopback by default: the key travels in plain HTTP, so
only the host itself should reach them.

On a server, reach the UI over SSH rather than publishing it:

```bash
ssh -L 3430:127.0.0.1:3430 you@server
```

For other machines to reach the gateway, change the binding in `.env`:

```dotenv
MAGPIE_GATEWAY_BIND=192.168.1.20   # the host's LAN or VPN address
MAGPIE_PUBLIC_URL=http://192.168.1.20:3425
```

Over the internet, prefer a VPN such as Tailscale or WireGuard to opening
`3425`. A reverse proxy in front of the container is the network too: its
clients need a gateway key like any other machine's.

## Client base URLs

On each other computer, point the agent at the gateway with a gateway key as
its API key:

| Client | Base URL |
| --- | --- |
| OpenAI | `http://<host>:3425/v1` |
| Anthropic | `http://<host>:3425` |
| Gemini | `http://<host>:3425` |

Model ids are `provider/model`, or a routing group's name. `GET /v1/models`
lists them.

## Gateway keys

Every request from outside the container — the host's own included — must
carry an enabled gateway key, and one without gets 401. Make a key for each
client, in the browser UI under **Gateway → Gateway keys** or from a
terminal:

```bash
docker exec magpie magpie gateway-key add "Laptop"
```

A key can carry its own daily, weekly or every-N-hours limit, and its own list
of models. The key named `magpie` is what an agent inside the container uses.

## Adding providers

In the browser UI, **Providers → Add provider**: pick a preset and enter a
key, or sign in to a subscription. A subscription's sign-in opens the
vendor's page in your browser and sends it back to `localhost` — that is your
own computer, not the container, so the page does not load. Copy the address
out of the address bar and paste it into the sign-in's **Callback URL** field.

From a terminal:

```bash
docker exec -it magpie magpie provider add deepseek sk-…
docker exec -it magpie magpie accounts add codex
```

The container has no agents to wire, so Magpie in it is a gateway: the agents
that use it run elsewhere. It does have what the Library's MCP servers need to
start (`npx`, `node`, `npm`, `uvx`, `uv`, `python`), though not a browser, so
Chrome DevTools' and Playwright's servers report no Chrome here.

## Configuration

Every setting lives in `.env`. The ones that matter:

| Variable | What it does |
| --- | --- |
| `MAGPIE_WEB_KEY` | **Required.** The browser UI's key, kept across restarts (16+ characters) |
| `MAGPIE_PUBLIC_URL` | The address other machines reach the gateway at, or a reverse proxy's base URL |
| `MAGPIE_WEB_URL` | The UI's own address, when a reverse proxy serves it at another URL |
| `MAGPIE_ALLOW_IPS` | The only addresses allowed to reach the gateway and the UI, as IPs and CIDR ranges |
| `MAGPIE_NAME` | The browser tab's title, to tell several deployments apart |
| `MAGPIE_DRAIN` | How long a stop waits for the requests in flight, streams included |
| `MAGPIE_TLS_CERT`, `MAGPIE_TLS_KEY` | A PEM certificate and its key, for HTTPS directly |
| `DISABLE_AUTOUPDATER` | Hold Claude Code at its version instead of letting Magpie keep it current |
| `MAGPIE_IMAGE` | The image to run — pin a release tag or a digest for a reproducible deploy |

`MAGPIE_ALLOW_IPS` on a public host is worth setting: a request from an
address that is not on the list gets 403 before its key is looked at, so a
leaked key is no use from elsewhere. Magpie judges the address of the
connection itself, never an `X-Forwarded-For` header.

## Storage

Everything Magpie writes is under `/config`, in the `magpie-config` volume:

| Path | Holds |
| --- | --- |
| `/config/magpie` | Magpie's own files: settings, providers, gateway keys, routing groups, and Bun, which plugins run on |
| `/config/home` | Sign-ins kept where their agent keeps them (`~/.codex`, `~/.claude…`) |
| `/config/cache` | The model catalog, and the Claude Code build Magpie downloaded |
| `/config/data`, `/config/state` | The rest of what Magpie keeps |

A restart, or a new container on the same volume, keeps your providers, keys,
sign-ins and plugins. Rename `MAGPIE_VOLUME_NAME` to run two deployments side
by side, each with its own.

## TLS

For HTTPS without a reverse proxy, mount a certificate and its key into the
container and point Magpie at them:

```dotenv
MAGPIE_TLS_CERT=/certs/fullchain.pem
MAGPIE_TLS_KEY=/certs/privkey.pem
MAGPIE_PUBLIC_URL=https://gateway.example.com
```

Both files are needed, or Magpie does not start. They are read again when
they change, so a certbot renewal is served without a restart. Uncomment the
`./certs:/certs:ro` mount in `docker-compose.yml` first.

## Updates

```bash
docker compose pull
docker compose up -d
```

Magpie releases several times a day. `latest` tracks the newest release,
`stable` the one from the weekly channel, `daily` the newest release whose CI
run passed. Pin a release tag in `MAGPIE_IMAGE` for a deploy that does not
change under you.

## Deployment platforms

**Coolify** — build pack "Docker Compose", compose file `docker-compose.yml`.
Set `MAGPIE_WEB_KEY` in the environment panel. The image is pulled from GHCR,
so nothing is built.

**Dockge / Portainer** — import `docker-compose.yml` and set the same
variable.

**Plain Docker** — the compose file is the whole deployment; `docker compose
up -d` is enough.

## Notes

- The image runs as `nonroot` (uid 65532). A bind-mounted `./config` needs
  `sudo chown -R 65532:65532 ./config`; the named volume needs nothing.
- Anyone holding the browser link can change Magpie and read every key it
  stores. Keep `3430` on loopback, on a VPN, or behind TLS.
- A request from the host itself arrives from Docker's bridge gateway
  (`172.17.0.1`), and rootless Docker and Docker Desktop show every client as
  one address of their own. Add those to `MAGPIE_ALLOW_IPS` when it is set.
- Magpie's drain default is 20 seconds and Docker's stop grace period is 10,
  so a stop cuts streams in flight. `MAGPIE_DRAIN` and
  `MAGPIE_STOP_GRACE_PERIOD` are raised in this deployment.

## License

MIT. See [LICENSE](LICENSE).

Magpie itself is MIT, © its authors — [yetone/magpie](https://github.com/yetone/magpie).
