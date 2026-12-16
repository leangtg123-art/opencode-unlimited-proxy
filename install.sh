#!/usr/bin/env bash
# One-command installer for opencode-unlimited-proxy.
#
#   curl -fsSL https://raw.githubusercontent.com/leangtg123-art/opencode-unlimited-proxy/main/install.sh | bash
#
# It checks the host, installs Docker if you want it, writes stack/.env with a
# random API key, starts the stack, and prints the endpoint.
#
# Options:
#   --accept-tos        Accept the Cloudflare WARP terms without the prompt
#   --yes               Assume yes for every question (implies --accept-tos)
#   --dir <path>        Where to put the checkout (default: ~/.opencode-unlimited-proxy)
#   --port <n>          API port when a fresh .env is written (default: 8080)
#   --webui-port <n>    Dashboard port when a fresh .env is written (default: 8081)
#   --pool-size <n>     WARP exits when a fresh .env is written (1-32)
#   -h, --help          Show this help
#
# Questions: Discord @leanianstudio.

set -euo pipefail

REPO_SLUG="leangtg123-art/opencode-unlimited-proxy"
TARBALL_URL="https://codeload.github.com/${REPO_SLUG}/tar.gz/refs/heads/main"
DEFAULT_DIR="${HOME}/.opencode-unlimited-proxy"

ACCEPT_TOS=0
ASSUME_YES=0
INSTALL_DIR="$DEFAULT_DIR"
OPT_PORT=""
OPT_WEBUI_PORT=""
OPT_POOL_SIZE=""
TMP_DIR=""

step() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[32m  ok\033[0m %s\n' "$*"; }
warn() { printf '\033[33m  !!\033[0m %s\n' "$*"; }
die()  { printf '\033[31m  xx %s\033[0m\n' "$*" >&2; exit 1; }

usage() {
    sed -n '2,19p' "$0" 2>/dev/null || cat <<'EOF'
Usage: install.sh [--accept-tos] [--yes] [--dir PATH]
                  [--port N] [--webui-port N] [--pool-size N]
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --accept-tos) ACCEPT_TOS=1; shift ;;
        --yes|-y)     ASSUME_YES=1; ACCEPT_TOS=1; shift ;;
        --dir)        INSTALL_DIR="${2:?--dir needs a path}"; shift 2 ;;
        --port)       OPT_PORT="${2:?--port needs a number}"; shift 2 ;;
        --webui-port) OPT_WEBUI_PORT="${2:?--webui-port needs a number}"; shift 2 ;;
        --pool-size)  OPT_POOL_SIZE="${2:?--pool-size needs a number}"; shift 2 ;;
        -h|--help)    usage; exit 0 ;;
        *)            die "Unknown option: $1 (try --help)" ;;
    esac
done

ask() {
    # ask "question" "default answer" -> 0 when yes
    local reply="$2"
    if [ -r /dev/tty ]; then
        printf '%s ' "$1" >&2
        read -r reply < /dev/tty || reply="$2"
    fi
    case "$reply" in
        y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

env_get() {
    # env_get KEY DEFAULT from stack/.env
    local value=""
    if [ -f "$ENV_FILE" ]; then
        value="$(sed -n "s/^$1=//p" "$ENV_FILE" | tail -n 1)"
    fi
    printf '%s' "${value:-$2}"
}

# Android is not a Docker host. Point at the phone setup instead of failing late.
case "${PREFIX:-}" in
    *com.termux*)
        die "Termux detected. Docker will not run inside Android. For OpenCode on the phone use https://github.com/leangtg123-art/opencode-termux-unlimited"
        ;;
esac

if [ "$(uname -s)" != "Linux" ]; then
    warn "This stack expects Linux. On macOS or Windows, bridge mode is the path: stack/docker-compose.bridge.yml"
fi

step "Checking Docker"
if ! command -v docker >/dev/null 2>&1; then
    [ "$(uname -s)" = "Linux" ] || die "Docker is missing. Install it first."
    if [ "$ASSUME_YES" = 1 ] || ask "Docker is missing. Install it from get.docker.com now? [Y/n]" y; then
        if [ "$(id -u)" -eq 0 ]; then
            curl -fsSL https://get.docker.com | sh
        elif command -v sudo >/dev/null 2>&1; then
            curl -fsSL https://get.docker.com | sudo sh
            if command -v systemctl >/dev/null 2>&1; then
                sudo systemctl enable --now docker >/dev/null 2>&1 || true
            fi
        else
            die "Need root or sudo to install Docker."
        fi
        ok "Docker installed"
    else
        die "Docker is required. Install it and run this again."
    fi
fi

DOCKER=(docker)
if ! docker info >/dev/null 2>&1; then
    if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
        warn "The Docker daemon needs root here, using sudo."
        DOCKER=(sudo docker)
    else
        die "Cannot reach the Docker daemon. Start it, or add $USER to the docker group."
    fi
fi
if ! "${DOCKER[@]}" compose version >/dev/null 2>&1; then
    die "Docker Compose v2 is missing. Install the docker-compose-plugin package."
fi
ok "$("${DOCKER[@]}" compose version --short 2>/dev/null || echo 'compose available')"

step "Fetching the source"
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

ROOT_DIR="$INSTALL_DIR"
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/stack/docker-compose.yml" ]; then
    ROOT_DIR="$SCRIPT_DIR"
    ok "Using this checkout: $ROOT_DIR"
elif [ -f "$ROOT_DIR/stack/docker-compose.yml" ]; then
    if [ -d "$ROOT_DIR/.git" ] && command -v git >/dev/null 2>&1; then
        git -C "$ROOT_DIR" pull --ff-only --quiet || warn "Could not update. Using the existing checkout."
    fi
    ok "Using existing install: $ROOT_DIR"
else
    if [ -d "$ROOT_DIR" ] && [ -n "$(ls -A "$ROOT_DIR" 2>/dev/null)" ]; then
        die "$ROOT_DIR is not empty and does not look like this repo. Pick another --dir."
    fi
    mkdir -p "$ROOT_DIR"
    if command -v git >/dev/null 2>&1; then
        git clone --depth 1 "https://github.com/${REPO_SLUG}.git" "$ROOT_DIR"
    else
        command -v curl >/dev/null 2>&1 || die "Need git or curl to download the source."
        TMP_DIR="$(mktemp -d)"
        trap 'rm -rf "$TMP_DIR"' EXIT
        curl -fsSL "$TARBALL_URL" -o "$TMP_DIR/repo.tar.gz"
        tar -xzf "$TMP_DIR/repo.tar.gz" -C "$ROOT_DIR" --strip-components=1
    fi
    ok "Installed to $ROOT_DIR"
fi

STACK_DIR="$ROOT_DIR/stack"
ENV_FILE="$STACK_DIR/.env"

step "Configuring"
if [ "$ACCEPT_TOS" != 1 ]; then
    if [ -r /dev/tty ]; then
        printf '\nCloudflare WARP carries the egress for this stack.\nTerms: https://www.cloudflare.com/application/terms/\n' >&2
        if ask "Accept the Cloudflare WARP terms and continue? [y/N]" n; then
            ACCEPT_TOS=1
        fi
    fi
fi
[ "$ACCEPT_TOS" = 1 ] || die "Terms not accepted. Re-run with --accept-tos (or answer y at the prompt)."

if [ -f "$ENV_FILE" ] && grep -q '^WARP_ACCEPT_TOS=0' "$ENV_FILE"; then
    sed -i 's/^WARP_ACCEPT_TOS=0/WARP_ACCEPT_TOS=1/' "$ENV_FILE"
    ok "Updated WARP_ACCEPT_TOS in the existing stack/.env"
fi

SETUP_ARGS=(--accept-tos --ipv6 auto)
if [ ! -f "$ENV_FILE" ]; then
    SETUP_ARGS+=(--generate-keys --force)
    if [ -n "$OPT_PORT" ]; then SETUP_ARGS+=(--port "$OPT_PORT"); fi
    if [ -n "$OPT_WEBUI_PORT" ]; then SETUP_ARGS+=(--webui-port "$OPT_WEBUI_PORT"); fi
    if [ -n "$OPT_POOL_SIZE" ]; then SETUP_ARGS+=(--pool-size "$OPT_POOL_SIZE"); fi
else
    ok "Keeping the existing stack/.env"
fi
bash "$ROOT_DIR/scripts/setup.sh" "${SETUP_ARGS[@]}"

API_KEY="$(env_get OPENCODE2API_SERVER_KEYS local-test-key)"
API_PORT="$(env_get LISTEN_PORT 8080)"
WEBUI_PORT="$(env_get WEBUI_PORT 8081)"
WEBUI_USER="$(env_get WEBUI_USERNAME admin)"
WEBUI_PASS="$(env_get WEBUI_PASSWORD '')"

step "Starting the gateway"
( cd "$STACK_DIR" && "${DOCKER[@]}" compose up -d )

if command -v curl >/dev/null 2>&1; then
    printf '  waiting for the engine'
    HEALTHY=0
    for _ in $(seq 1 30); do
        if curl -fsS "http://127.0.0.1:${API_PORT}/healthz" >/dev/null 2>&1; then
            printf '\n'
            ok "Engine answered /healthz"
            HEALTHY=1
            break
        fi
        printf '.'
        sleep 1
    done
    if [ "$HEALTHY" != 1 ]; then
        printf '\n'
        warn "No /healthz answer yet. WARP registration can take a minute: cd $STACK_DIR && ${DOCKER[*]} compose logs -f opencode-engine"
    fi
fi

cat <<EOF

$(printf '\033[1;32mDone. The gateway is local only.\033[0m')

  API        http://127.0.0.1:${API_PORT}/v1
  API key    ${API_KEY}
  Dashboard  http://127.0.0.1:${WEBUI_PORT}  (${WEBUI_USER} / ${WEBUI_PASS:-see stack/config.json})
  Logs       cd ${STACK_DIR} && ${DOCKER[*]} compose logs -f opencode-engine
  Stop       cd ${STACK_DIR} && ${DOCKER[*]} compose down
  Update     cd ${ROOT_DIR} && git pull && ${DOCKER[*]} compose -f stack/docker-compose.yml up -d

Point OpenCode at it in ~/.config/opencode/opencode.jsonc:

{
  "model": "opencode-unlimited-proxy/beam-free",
  "provider": {
    "opencode-unlimited-proxy": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "opencode-unlimited-proxy",
      "options": {
        "baseURL": "http://127.0.0.1:${API_PORT}/v1",
        "apiKey": "${API_KEY}"
      },
      "models": { "beam-free": {} }
    }
  }
}

Then: opencode run "say pong"

Bugs and questions: Discord @leanianstudio
EOF
