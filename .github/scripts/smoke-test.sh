#!/usr/bin/env bash
# Smoke test for one addon image: start it the way Home Assistant would
# (options in /data/options.json, /config mounted) and check that the MCP
# endpoint answers an initialize request, and that it enforces the api_key
# when the addon's schema has one.
#
# Usage: smoke-test.sh <addon-dir> <image>

# wait_for_log and mcp_session are used as conditions on purpose.
# shellcheck disable=SC2310
set -euo pipefail

addon=${1:?addon directory}
image=${2:?image tag}
name="smoke-${addon}"
key="smoke-test-key"

config_yaml="${addon}/config.yaml"
# The first entry under `ports:` (container port = default host port).
port=$(sed -n 's#^  \([0-9][0-9]*\)/tcp: [0-9][0-9]*$#\1#p' "${config_yaml}" | head -n 1)
[[ -n "${port}" ]] || { echo "No port under ports: in ${config_yaml}" >&2; exit 1; }

# Start the container the way Supervisor does: on the host network only when
# the app asks for it, otherwise with its port published.
if grep -q '^host_network: true$' "${config_yaml}"; then
  net_args=(--network host)
else
  net_args=(-p "127.0.0.1:${port}:${port}")
fi
# Supervisor runs Docker's init as PID 1 unless the app sets `init: false`.
if ! grep -q '^init: false$' "${config_yaml}"; then
  net_args+=(--init)
fi
# Apps on the host network have a `port` option; the others a fixed port.
has_port_option=false
if grep -q '^  port: ' "${config_yaml}"; then
  has_port_option=true
fi

requires_key=false
if grep -q '^  api_key: password$' "${config_yaml}"; then
  requires_key=true
fi

# shellcheck source=.github/scripts/annotate.sh
. "$(dirname "$0")/annotate.sh"

fail() {
  local logs
  logs=$(docker logs --tail 40 "${name}" 2>&1 || true)
  annotate_error "smoke test failed: ${addon}" "$1"$'\n'"--- container log (last 40 lines) ---"$'\n'"${logs}"
  echo "FAIL: $1" >&2
  exit 1
}

work=$(mktemp -d)
mkdir -p "${work}/data" "${work}/config"

cleanup() {
  local logs
  logs=$(docker logs "${name}" 2>&1 || true)
  # Keep every phase's log for the "no secrets in the log" check.
  printf '%s\n' "${logs}" >> "${work}/all.log"
  echo "::group::Container log (${name})"
  printf '%s\n' "${logs}"
  echo "::endgroup::"
  docker rm -f "${name}" >/dev/null 2>&1 || true
}
trap cleanup EXIT

path=/mcp
entrypoint=()
# Option values that must never appear in the log (besides the secrets).
log_values=()
case "${addon}" in
  mcp-filesystem)
    options='{"allowed_paths": ["/config"]}'
    ;;
  mcp-git)
    options='{"repo_path": "/config", "ssh_key_path": "/config/.ssh/smoke_test_key"}'
    log_values=(/config/.ssh/smoke_test_key)
    git -C "${work}/config" init -q
    ;;
  mcp-node-red)
    options='{"node_red_url": "http://127.0.0.1:18801", "node_red_user": "smoke-test-user", "node_red_password": "smoke-test-password"}'
    log_values=(http://127.0.0.1:18801 smoke-test-user smoke-test-password)
    ;;
  mcp-influxdb)
    options='{"influxdb_url": "http://127.0.0.1:18086", "influxdb_database": "smoke_test_db", "influxdb_user": "smoke-test-user", "influxdb_password": "smoke-test-password"}'
    log_values=(http://127.0.0.1:18086 smoke_test_db smoke-test-user smoke-test-password)
    ;;
  mcp-azure)
    # run.sh blocks on an interactive `az login`; start the server directly
    # for the HTTP checks. A (fake) organization also starts the DevOps
    # upstream, so both stdio servers have to come up.
    options='{"devops_organization": "smoke-test-org", "devops_projects": [], "read_only": true}'
    log_values=(smoke-test-org)
    path=/azure/mcp
    entrypoint=(--entrypoint node)
    ;;
  *)
    echo "Unknown addon: ${addon}" >&2
    exit 1
    ;;
esac

write_options() {
  jq -n --argjson base "${options}" --argjson port "${port}" --arg key "$1" \
    --argjson with_port "${has_port_option}" \
    '$base + {api_key: $key} + (if $with_port then {port: $port} else {} end)' \
    > "${work}/data/options.json"
}

start() {
  local cmd=()
  if [[ "${addon}" = mcp-azure ]]; then cmd=(/app/src/server.js); fi
  docker run -d --name "${name}" "${net_args[@]}" \
    -v "${work}/data:/data" -v "${work}/config:/config" \
    "${entrypoint[@]}" "${image}" "${cmd[@]}" >/dev/null
}

http_code() {
  # $1: extra curl args (an Authorization header or nothing)
  curl -s -o /dev/null -w '%{http_code}' --max-time 10 \
    -H 'Content-Type: application/json' \
    -H 'Accept: application/json, text/event-stream' \
    "$@" \
    -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"smoke-test","version":"1"}}}' \
    "http://127.0.0.1:${port}${path}" || true
}

if [[ "${requires_key}" = true ]]; then
  echo "--- An empty api_key must stop the addon from starting"
  write_options ""
  start
  running=true
  for _ in $(seq 1 60); do
    running=$(docker inspect -f '{{.State.Running}}' "${name}")
    [[ "${running}" = false ]] && break
    sleep 1
  done
  if [[ "${running}" != false ]]; then
    fail "addon is still running with an empty api_key"
  fi
  rc=$(docker inspect -f '{{.State.ExitCode}}' "${name}")
  [[ "${rc}" != 0 ]] || fail "exited 0 with an empty api_key"
  echo "ok: exited with code ${rc}"
  cleanup
fi

# wait_until_up: wait until ${path} answers, failing if the container exits.
# Sets ${code} to the HTTP status of an initialize request with the key.
wait_until_up() {
  local running rc
  code=000
  for _ in $(seq 1 120); do
    running=$(docker inspect -f '{{.State.Running}}' "${name}")
    if [[ "${running}" != true ]]; then
      rc=$(docker inspect -f '{{.State.ExitCode}}' "${name}")
      fail "container exited during startup (exit code ${rc})"
    fi
    code=$(http_code -H "Authorization: Bearer ${key}")
    [[ "${code}" != 000 ]] && break
    sleep 1
  done
}

echo "--- Start with an api_key and wait for ${path} on port ${port}"
write_options "${key}"
start
wait_until_up

echo "initialize with the key: HTTP ${code}"
[[ "${code}" = 200 ]] || fail "initialize with the key returned HTTP ${code}, expected 200"

if [[ "${requires_key}" = true ]]; then
  for header in "" "Authorization: Bearer " "Authorization: Bearer wrong-key"; do
    if [[ -n "${header}" ]]; then code=$(http_code -H "${header}"); else code=$(http_code); fi
    echo "initialize with '${header:-no header}': HTTP ${code}"
    [[ "${code}" = 401 ]] || fail "initialize with '${header:-no header}' returned HTTP ${code}, expected 401"
  done
else
  echo "note: ${config_yaml} has no api_key option; auth checks skipped"
fi

# Supervisor marks an app healthy or unhealthy from the image's HEALTHCHECK.
has_healthcheck=$(docker image inspect -f '{{if .Config.Healthcheck}}yes{{end}}' "${image}")
if [[ "${has_healthcheck}" == yes ]]; then
  echo "--- The image's HEALTHCHECK must report healthy"
  status=
  for _ in $(seq 1 150); do
    status=$(docker inspect -f '{{.State.Health.Status}}' "${name}")
    [[ "${status}" == healthy || "${status}" == unhealthy ]] && break
    sleep 1
  done
  [[ "${status}" == healthy ]] || fail "health status is '${status}', expected healthy"
  echo "ok: container is healthy"
else
  echo "note: the image has no HEALTHCHECK; health check skipped"
fi

echo "--- A container recreated with the same /data must start again"
cleanup
start
wait_until_up
[[ "${code}" == 200 ]] || fail "after recreating the container, initialize returned HTTP ${code}, expected 200"
echo "ok: recreated container answers (HTTP ${code})"

# mcp_post <session id> <json>: POST one JSON-RPC message to ${path}.
mcp_post() {
  curl -s --max-time 60 \
    -H 'Content-Type: application/json' \
    -H 'Accept: application/json, text/event-stream' \
    -H "Authorization: Bearer ${key}" \
    -H "Mcp-Session-Id: $1" \
    -d "$2" "http://127.0.0.1:${port}${path}" || true
}

# mcp_session: initialize an MCP session on ${path} and print its id.
mcp_session() {
  local headers sid
  headers=$(curl -s -D - -o /dev/null --max-time 10 \
    -H 'Content-Type: application/json' \
    -H 'Accept: application/json, text/event-stream' \
    -H "Authorization: Bearer ${key}" \
    -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"smoke-test","version":"1"}}}' \
    "http://127.0.0.1:${port}${path}" || true)
  sid=$(sed -n 's/^[Mm]cp-[Ss]ession-[Ii]d: *\([^[:space:]]*\).*/\1/p' <<<"${headers}")
  [[ -n "${sid}" ]] || return 1
  mcp_post "${sid}" '{"jsonrpc":"2.0","method":"notifications/initialized"}' >/dev/null
  echo "${sid}"
}

# wait_for_log <extended regex> <seconds>: succeed once the container log
# matches. The log goes into a variable first: piping `docker logs` into
# `grep -q` can fail under pipefail when grep exits early.
wait_for_log() {
  local logs
  for _ in $(seq 1 "$2"); do
    logs=$(docker logs "${name}" 2>&1 || true)
    if grep -Eq -- "$1" <<<"${logs}"; then return 0; fi
    sleep 1
  done
  return 1
}

if [[ "${addon}" = mcp-azure ]]; then
  # The HTTP endpoint answers before the stdio servers are up, so a server
  # that crashes at start (e.g. azmcp without ICU) would otherwise pass.
  echo "--- Both upstream MCP servers must report Ready"
  for id in azure devops; do
    wait_for_log "^\[${id}\] Ready" 120 || fail "no '[${id}] Ready' in the container log within 120s"
    echo "ok: [${id}] Ready"
  done

  echo "--- run.sh without an az session must start a device-code login"
  cleanup
  docker run -d --name "${name}" "${net_args[@]}" \
    -v "${work}/data:/data" -v "${work}/config:/config" "${image}" >/dev/null
  if wait_for_log 'enter the code [A-Z0-9]+' 90; then
    echo "ok: device-code prompt shown"
  else
    # Needs login.microsoftonline.com, so a network problem must not fail CI.
    logs=$(docker logs --tail 20 "${name}" 2>&1 || true)
    annotate_warning "smoke test: ${addon}" "no device-code prompt within 90s (needs login.microsoftonline.com)"$'\n'"${logs}"
    echo "WARN: no device-code prompt within 90s" >&2
  fi
  # No HTTP server runs during the login, but the app must not turn
  # unhealthy: the Supervisor watchdog would restart it mid-login.
  if [[ "${has_healthcheck}" == yes ]]; then
    status=
    for _ in $(seq 1 75); do
      status=$(docker inspect -f '{{.State.Health.Status}}' "${name}")
      [[ "${status}" == healthy || "${status}" == unhealthy ]] && break
      sleep 1
    done
    [[ "${status}" == healthy ]] || fail "health status during the login is '${status}', expected healthy"
    echo "ok: healthy while the login is pending"
  fi

  echo "--- DevOps-only with a PAT: run.sh must skip az login"
  cleanup
  pat="smoke-test-fake-pat"
  # A tiny max_result_chars (below HA's schema minimum, which this script
  # bypasses) makes even the fake organisation's error result get truncated.
  options=$(jq -n --argjson base "${options}" --arg pat "${pat}" '$base + {azure_enabled: false, devops_pat: $pat, max_result_chars: 5}')
  write_options "${key}"
  docker run -d --name "${name}" "${net_args[@]}" \
    -v "${work}/data:/data" -v "${work}/config:/config" "${image}" >/dev/null
  wait_for_log 'no az login needed' 30 || fail "run.sh did not skip az login in DevOps-only PAT mode"
  wait_for_log '^\[devops\] Authentication: personal access token' 30 || fail "DevOps server did not use the PAT"
  wait_for_log '^\[devops\] Ready' 120 || fail "no '[devops] Ready' in PAT mode within 120s"
  echo "ok: az login skipped, [devops] Ready with a PAT"
  path=/devops/mcp
  code=$(http_code -H "Authorization: Bearer ${key}")
  [[ "${code}" = 200 ]] || fail "PAT mode: ${path} with the key returned HTTP ${code}, expected 200"
  path=/azure/mcp
  code=$(http_code -H "Authorization: Bearer ${key}")
  [[ "${code}" = 404 ]] || fail "PAT mode: ${path} returned HTTP ${code}, expected 404 (azure_enabled is off)"
  echo "ok: /devops/mcp 200, /azure/mcp 404"
  logs=$(docker logs "${name}" 2>&1 || true)
  pat_b64=$(printf 'mcp-azure:%s' "${pat}" | base64)
  if grep -Fq -- "${pat}" <<<"${logs}" || grep -Fq -- "${pat_b64}" <<<"${logs}"; then
    fail "the PAT appears in the container log"
  fi
  if grep -Eq 'enter the code [A-Z0-9]+' <<<"${logs}"; then
    fail "device-code login started although az login is not needed"
  fi
  echo "ok: PAT not in the log, no device-code login"

  echo "--- search_code: top is capped and advertised as at most 5"
  path=/devops/mcp
  sid=$(mcp_session) || fail "could not open an MCP session on ${path}"
  tools=$(mcp_post "${sid}" '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' | sed -n 's/^data: //p')
  jq -e '.result.tools[] | select(.name == "search_code") | .inputSchema.properties.top.maximum == 5' <<<"${tools}" >/dev/null \
    || fail "tools/list does not advertise maximum 5 for search_code.top"
  result=$(mcp_post "${sid}" '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"search_code","arguments":{"searchText":"smoke","top":20}}}')
  grep -Fq 'the app capped top 20 -> 5' <<<"${result}" || fail "search_code result has no cap note: ${result:0:300}"
  wait_for_log '^\[devops\] search_code: capped top 20 -> 5' 10 || fail "no cap line in the log"
  echo "ok: search_code top 20 capped to 5"

  echo "--- Tool results are cut off at max_result_chars"
  grep -Fq 'the app truncated this result to the first 5 of' <<<"${result}" || fail "search_code result has no truncation note: ${result:0:300}"
  wait_for_log '^\[devops\] search_code: result truncated [0-9,]+ -> 5 chars' 10 || fail "no truncation line in the log"
  wait_for_log '^Max tool result size: 5 characters' 5 || fail "startup log does not show max_result_chars"
  echo "ok: result truncated to max_result_chars, with a note"

  echo "--- A killed upstream is logged with its signal and restarted"
  # The [s] keeps this shell's own command line from matching.
  docker exec "${name}" sh -c 'for p in /proc/[0-9]*; do grep -q "mcp-server-azuredevop[s]" "$p/cmdline" 2>/dev/null && kill -KILL "${p#/proc/}"; done; true'
  wait_for_log '^\[devops\] Upstream exited \(signal SIGKILL\)' 30 || fail "no 'Upstream exited (signal SIGKILL)' in the log"
  restarted=false
  for _ in $(seq 1 90); do
    logs=$(docker logs "${name}" 2>&1 || true)
    ready=$(grep -c '^\[devops\] Ready' <<<"${logs}" || true)
    if [[ "${ready}" -ge 2 ]]; then restarted=true; break; fi
    sleep 1
  done
  [[ "${restarted}" = true ]] || fail "DevOps server did not come back after SIGKILL"
  echo "ok: SIGKILL logged, DevOps server restarted"
fi

echo "--- Secret option values must never appear in any log"
logs=$(docker logs "${name}" 2>&1 || true)
printf '%s\n' "${logs}" >> "${work}/all.log"
for secret in "${key}" "${pat:-}"; do
  [[ -n "${secret}" ]] || continue
  if grep -Fq -- "${secret}" "${work}/all.log"; then
    fail "a secret option value appears in the container log"
  fi
done
echo "ok: api_key${pat:+ and devops_pat} not in any log"

# Option values are never logged either, only option names.
for value in "${log_values[@]}"; do
  if grep -Fq -- "${value}" "${work}/all.log"; then
    fail "the option value '${value}' appears in the container log; log option names only"
  fi
done
[[ "${#log_values[@]}" -eq 0 ]] || echo "ok: option values (${#log_values[@]} checked) not in any log"

echo "PASS: ${addon}"
