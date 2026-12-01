# Changelog

## 1.2.0

- `influxdb_password` is now a password field, so the UI masks it. `influxdb_url` must be a valid URL, and `influxdb_user`/`influxdb_password` are optional.
- Supports amd64 as well as aarch64.
- Health check: Home Assistant now shows whether the app is healthy (Docker `HEALTHCHECK`).
- Python dependencies are pinned to exact versions, and the base image is pinned by digest.
- Runs under Docker's init process (`init: false` removed), which cleans up finished child processes.
- A missing or malformed options file now stops the app with a clear message.
- Option names and descriptions on the Configuration tab (`translations/en.yaml`), and a Documentation tab (`DOCS.md`).

## 1.1.1

- Restore the `mcp<2` pin that a dependency update had removed: `mcp` 2.x renamed `FastMCP`, so the addon failed at startup.

## 1.1.0

- **Breaking:** the MCP endpoint now requires a bearer token. Set the new `api_key` option (e.g. `openssl rand -hex 32`) and set **Auth** to `Bearer` with that key in Open WebUI. The addon refuses to start with an empty `api_key`.
- Pin the MCP Python SDK to `<2`: `mcp` 2.x renamed `FastMCP`, which made fresh installs fail at startup.
