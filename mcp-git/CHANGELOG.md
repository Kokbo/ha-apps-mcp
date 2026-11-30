# Changelog

## 1.2.0

- **Breaking:** no longer uses host networking, and the `port` option is gone. The port inside the app is fixed at 3002; change the port on the host under **Network** if needed. Clients keep using `http://localhost:3002/mcp`.
- Maps the configuration folder with `homeassistant_config` (replaces the deprecated `config` map); it's still at `/config`.
- Supports amd64 as well as aarch64.
- The log no longer shows the repository and SSH key paths.
- Health check: Home Assistant now shows whether the app is healthy (Docker `HEALTHCHECK`).
- Builds from a lockfile (`npm ci`), and the base image is pinned by digest, so every install gets the same dependencies.
- Runs under Docker's init process (`init: false` removed), which cleans up finished child processes.
- A missing or malformed options file now stops the app with a clear message.
- Option names and descriptions on the Configuration tab (`translations/en.yaml`), and a Documentation tab (`DOCS.md`).

## 1.1.1

- Dependency update: zod v4.

## 1.1.0

- **Breaking:** the MCP endpoint now requires a bearer token. Set the new `api_key` option (e.g. `openssl rand -hex 32`) and set **Auth** to `Bearer` with that key in Open WebUI. The addon refuses to start with an empty `api_key`.
