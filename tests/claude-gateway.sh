#!/usr/bin/env bash
# Offline health, credential-file, and lifecycle checks for the gateway helper.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tool="$root/bin/claude-gateway"
test_dir="$(mktemp -d)"
trap 'rm -rf -- "$test_dir"' EXIT
export HOME="$test_dir/home" PATH="$test_dir/bin:$PATH"
export GATEWAY_TEST_CALLS="$test_dir/calls"
unset DOCKER_CONTEXT DOCKER_HOST
mkdir -p "$HOME" "$test_dir/bin"
gateway="$HOME/.local/share/codex-claude-gateway"

cat > "$test_dir/bin/cosign" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == verify && "$2" == --certificate-identity && "$#" -eq 6 &&
   "$6" == ghcr.io/berriai/litellm@sha256:* ]] || exit 99
exit "${GATEWAY_TEST_SIG_FAILURE:-0}"
EOF
cat > "$test_dir/bin/docker" <<'EOF'
#!/usr/bin/env bash
set -eu
case "$*" in
  'context show') printf '%s\n' 'desktop-linux' ;;
  'context inspect desktop-linux --format '*) printf '%s\n' 'unix:///mock/docker.sock' ;;
  'version --format {{.Server.Version}}') printf '%s\n' "${GATEWAY_TEST_DOCKER_VERSION:-29.0.1}" ;;
  'compose version') ;;
  'compose --env-file .env -f compose.yaml '*)
    [[ -z "${LITELLM_MASTER_KEY+x}" && -z "${COMPOSE_PROJECT_NAME+x}" ]] || exit 99
    [[ -f .env && -f compose.yaml ]] || exit 99
    shift 5
    printf '%s\n' "$*" >> "$GATEWAY_TEST_CALLS"
    case "$*" in
      'config --quiet'|'up -d'|'ps -a'|'stop') ;;
      'port litellm 4000') printf '%s\n' '127.0.0.1:4000' ;;
      *) exit 99 ;;
    esac
    ;;
  *) exit 99 ;;
esac
EOF
cat > "$test_dir/bin/curl" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == -q && "$2" == --noproxy && "${!#}" == http://127.0.0.1:4000/health/readiness ]] || exit 99
printf '%s' "${GATEWAY_TEST_HEALTH_STATUS:-200}"
EOF
chmod +x "$test_dir/bin/"*

expect_failure() {
  local diagnostic="$1"
  shift
  if "$@" > "$test_dir/output" 2>&1; then
    printf 'Expected gateway helper to fail with: %s\n' "$diagnostic" >&2
    exit 1
  fi
  grep -Fq -- "$diagnostic" "$test_dir/output"
}

expect_failure 'run claude-gateway setup' "$tool" start
expect_failure 'image verification failed' env GATEWAY_TEST_SIG_FAILURE=1 "$tool" setup
[[ ! -e "$gateway" ]]
"$tool" setup > "$test_dir/output"
cmp "$root/config/claude-gateway/compose.yaml" "$gateway/compose.yaml"
python3 -I - "$gateway" "$test_dir/output" <<'PY'
from pathlib import Path
import re
import sys

gateway, output = map(Path, sys.argv[1:])
env_path = gateway / ".env"
assert gateway.stat().st_mode & 0o777 == 0o700
assert env_path.stat().st_mode & 0o777 == 0o600
entries = dict(line.split("=", 1) for line in env_path.read_text().splitlines())
for key in ("LITELLM_MASTER_KEY", "LITELLM_SALT_KEY", "POSTGRES_PASSWORD"):
    assert re.fullmatch(r"(?:sk-)?[0-9a-f]{64}", entries[key])
    assert entries[key] not in output.read_text()
assert entries["LITELLM_MASTER_KEY"] != entries["LITELLM_SALT_KEY"]
PY
cp "$gateway/.env" "$test_dir/env-before"
"$tool" setup > "$test_dir/output"
grep -Fq 'already exists' "$test_dir/output"
cmp "$gateway/.env" "$test_dir/env-before"

expect_failure 'local Docker context' env DOCKER_HOST=ssh://docker.example.test "$tool" start
expect_failure 'Docker Engine 28 or newer' env GATEWAY_TEST_DOCKER_VERSION=27.5.0 "$tool" start
env LITELLM_MASTER_KEY=override COMPOSE_PROJECT_NAME=override "$tool" start > "$test_dir/output"
"$tool" status > "$test_dir/output"
grep -Fq 'Gateway ready' "$test_dir/output"
"$tool" stop > "$test_dir/output"
printf '%s\n' 'config --quiet' 'up -d' 'ps -a' 'port litellm 4000' 'stop' | cmp - "$GATEWAY_TEST_CALLS"
cmp "$gateway/.env" "$test_dir/env-before"
expect_failure 'gateway not ready (503)' env GATEWAY_TEST_HEALTH_STATUS=503 "$tool" status
