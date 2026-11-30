# Changelog

## 1.2.0

- `node_red_password` is now a password field, so the UI masks it. `node_red_url` must be a valid URL, and `node_red_user`/`node_red_password` are optional.
- Supports amd64 as well as aarch64.
- The log no longer shows the Node-RED URL.
- Health check: Home Assistant now shows whether the app is healthy (Docker `HEALTHCHECK`).
- Builds from a lockfile (`npm ci`), and the base image is pinned by digest, so every install gets the same dependencies.
- Runs under Docker's init process (`init: false` removed), which cleans up finished child processes.
- A missing or malformed options file now stops the app with a clear message.
- Option names and descriptions on the Configuration tab (`translations/en.yaml`), and a Documentation tab (`DOCS.md`).

## 1.1.1

- Dependency update: zod v4.

## 1.1.0

- **Breaking:** the MCP endpoint now requires a bearer token. Set the new `api_key` option (e.g. `openssl rand -hex 32`) and set **Auth** to `Bearer` with that key in Open WebUI. The addon refuses to start with an empty `api_key`.
