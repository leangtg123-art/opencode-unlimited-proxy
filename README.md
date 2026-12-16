<p align="center">
  <img src="docs/media/logo.svg" width="112" alt="opencode-unlimited-proxy logo">
</p>

<h1 align="center">opencode-unlimited-proxy</h1>

<p align="center">
  A local, OpenAI-compatible gateway for the OpenCode free tier.<br>
  No upstream API key, no bill.
</p>

<p align="center">
  <a href="https://github.com/leangtg123-art/opencode-unlimited-proxy/actions/workflows/ci.yml"><img src="https://github.com/leangtg123-art/opencode-unlimited-proxy/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/leangtg123-art/opencode-unlimited-proxy?color=34d399" alt="MIT"></a>
  <img src="https://img.shields.io/badge/docker-compose%20v2-2496ED?logo=docker&logoColor=white" alt="Docker Compose v2">
  <img src="https://img.shields.io/badge/engine-opencode2api%20v1.4.5-818cf8" alt="opencode2api v1.4.5">
  <img src="https://img.shields.io/badge/platform-linux%20%7C%20amd64%20%7C%20arm64-0d1117" alt="Linux, amd64 and arm64">
  <img src="https://img.shields.io/badge/discord-%40leanianstudio-5865F2?logo=discord&logoColor=white" alt="Discord @leanianstudio">
</p>

<p align="center">
  <img src="docs/media/demo.gif" alt="A direct call gets 403 FreeTierError; the same call through the gateway answers 42">
</p>

The top half of that clip is a direct call to the free tier, and it gets refused. The bottom half is the same call through the gateway, and it answers. The engine sends the request the way the official client does. The WARP pool gives each exit its own egress block, because the free-tier quota is metered per block rather than per request.

## Install

One paste:

```bash
curl -fsSL https://raw.githubusercontent.com/leangtg123-art/opencode-unlimited-proxy/main/install.sh | bash
```

The script checks the host, installs Docker if you say yes, detects your IPv6 prefix, writes a random API key, starts the stack, and prints the endpoint. You accept the Cloudflare WARP terms once at the prompt.

Unattended, for a VPS:

```bash
curl -fsSL https://raw.githubusercontent.com/leangtg123-art/opencode-unlimited-proxy/main/install.sh | bash -s -- --accept-tos --yes
```

Everything goes to `~/.opencode-unlimited-proxy`. Use `--dir`, `--port`, `--webui-port` or `--pool-size` if you need something else.

On a phone? Docker does not run inside Termux. Use [opencode-termux-unlimited](https://github.com/leangtg123-art/opencode-termux-unlimited) there.

## What you get

| What | Where |
|---|---|
| OpenAI-compatible API | `http://127.0.0.1:8080/v1` |
| Web dashboard | `http://127.0.0.1:8081`, login `admin` with the password the installer prints |
| Engine | `ghcr.io/jasonxu114514/opencode2api:v1.4.5` |
| Models | whatever `curl -s http://127.0.0.1:8080/v1/models -H "Authorization: Bearer local-test-key"` returns today |

Both listeners bind to loopback. Nothing is exposed to the network unless you widen it yourself.

## Point OpenCode at it

```jsonc
// ~/.config/opencode/opencode.jsonc
{
  "model": "opencode-unlimited-proxy/beam-free",
  "provider": {
    "opencode-unlimited-proxy": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "opencode-unlimited-proxy",
      "options": {
        "baseURL": "http://127.0.0.1:8080/v1",
        "apiKey": "local-test-key"
      },
      "models": { "beam-free": {} }
    }
  }
}
```

Then `opencode run "say pong"`. Swap `local-test-key` for the key the installer printed. `/v1/models` is the real catalogue; model names move around upstream.

## Day to day

```bash
cd ~/.opencode-unlimited-proxy/stack
docker compose logs -f opencode-engine   # follow the engine
docker compose down                      # stop everything
```

Update with `cd ~/.opencode-unlimited-proxy && git pull && docker compose -f stack/docker-compose.yml up -d`.

Health check: `curl -s http://127.0.0.1:8080/healthz | jq .warp`. You want `status: ready` and a non-zero `active` count.

Have your own proxies and no taste for WARP? Set `warp.enabled` to `false`, list them in `proxies`, then start just the services that matter: `docker compose up -d config-init opencode-engine`. There is a bridge-mode compose file for hosts without host networking too.

## If it breaks

| Symptom | What it means |
|---|---|
| `403 FreeTierError` | Read the message. "Only from within OpenCode" is a fingerprint gate; "not available in your country" is a region block that no header fixes. |
| `429 FreeUsageLimitError` | The egress block is out of budget. Daily reset is 00:00 UTC. Raise `pool_size` or point `WARP_SOURCE_IPV6` at a routed /64. |
| `warp: starting` in `/healthz` | WARP is still registering, or outbound UDP 2408 is blocked. Check `docker compose logs opencode-engine`. |
| Empty answer, HTTP 200 | A reasoning model spent the budget thinking. Raise `max_tokens`. |
| Config edits ignored | The engine reads its named volume. `config-init` reseeds it on the next `up`. |

## Under the hood

Two moving parts. The engine reproduces the client fingerprint and rotates exits on `429` or `403`. The pool registers WARP exits and binds each one to a different source address from your routed /64, which gives every exit its own quota block. More on the gates and the measurements: [free-tier gates](docs/free-tier-gates.md) and the [gate timeline](docs/gate-timeline.md).

## Tests

148 tests, standard library only:

```bash
python3 -m unittest discover -s tests -v
```

CI runs the same suite, plus shellcheck, a JSON parse pass, a compose validation and a check that the generated compose file still matches its generator.

## Contact

Bugs, odd 403s, questions: Discord **@leanianstudio**. The [issue tracker](https://github.com/leangtg123-art/opencode-unlimited-proxy/issues) works too.

Contributions: [CONTRIBUTING.md](CONTRIBUTING.md). Security reports: [SECURITY.md](SECURITY.md).

## Legal

The default egress runs through Cloudflare WARP, under the [Cloudflare Application Terms](https://www.cloudflare.com/application/terms/). The installer never accepts them for you. Rotating egress to appear as multiple users may also run against OpenCode's terms, which are not checked here. Running this on your own box, at your own scale, is your call.

The engine image is GPL-3.0 and only referenced, never bundled. This repository's own code is MIT. See [NOTICE](NOTICE) and [LICENSE](LICENSE).

## Credits

- [opencode](https://github.com/sst/opencode) by the SST team.
- `opencode2api` engine by [jasonxu114514](https://github.com/jasonxu114514).
- Forked from [ebouther/opencode-unlimited-proxy](https://github.com/ebouther/opencode-unlimited-proxy).
- WARP pool code from [alztrk/opencode-ip-rotator](https://github.com/alztrk/opencode-ip-rotator).
