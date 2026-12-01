# MCP InfluxDB Server – documentation

This app gives an MCP client, such as Open WebUI, read access to InfluxDB 1.8.x: raw InfluxQL queries, measurements, databases and recent values. It's meant for the history that Home Assistant's InfluxDB integration records.

## Installation

1. Add this repository: **Settings → Apps → App store → ⋮ → Repositories**, then `https://github.com/Kokbo/ha-apps-mcp`.
2. Install **MCP InfluxDB Server**.
3. On the **Configuration** tab, set `api_key` and check the InfluxDB options (see below), then start the app.
4. Check the **Log** tab for `Uvicorn running on http://0.0.0.0:3004`.

## Options

| Option | Default | Description |
|--------|---------|-------------|
| `port` | `3004` | Port on the host for the MCP endpoint. |
| `api_key` | *(empty, required)* | Bearer token clients must send (`Authorization: Bearer <api_key>`). Generate one with `openssl rand -hex 32`. The app refuses to start without it. |
| `influxdb_url` | `http://localhost:8086` | Base URL of the InfluxDB HTTP API. |
| `influxdb_database` | `homeassistant` | Default database for queries. |
| `influxdb_user` | *(empty)* | User, if InfluxDB authentication is enabled. |
| `influxdb_password` | *(empty)* | Password of that user. |

## Network

| Port | Description |
|------|-------------|
| `3004/tcp` (or `port`) | MCP Streamable HTTP endpoint at `/mcp` |

This app uses **host networking**: the default `influxdb_url` (`http://localhost:8086`) reaches an InfluxDB that listens on the Home Assistant host, such as the InfluxDB app. That's why the port is set with the `port` option rather than under **Network**.

Clients on the same machine reach the app at `http://localhost:3004/mcp`, other devices at `http://<home-assistant-ip>:3004/mcp`. **Never expose this port to the internet.** The `api_key` is the only thing protecting it, and `query` runs any InfluxQL statement the InfluxDB user is allowed to run. Give the app a read-only InfluxDB user.

## Data and backups

The app keeps no state of its own. Its backup only contains the options, including the `api_key` and the InfluxDB password.

## Open WebUI

In Open WebUI, go to **Admin Panel → Settings → External Tools → + Add Connection**:

| Field | Value |
|-------|-------|
| Type | `MCP (Streamable HTTP)` |
| URL | `http://localhost:3004/mcp` |
| Auth | `Bearer`, key = the app's `api_key` |
| Function Name Filter List | `,` (a single comma) |

Example questions: *"What was the average outside temperature per hour today?"* or *"Which measurements are recorded?"*

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `ERROR: the 'api_key' option is empty` | Set `api_key` and start the app again. |
| Tool calls fail with 401 | The key in Open WebUI differs from `api_key`, or it's empty there. |
| Tools fail with "connection refused" | InfluxDB isn't reachable at `influxdb_url`. Check the URL and that InfluxDB is running. |
| Tools fail with "authorization failed" | Set `influxdb_user` and `influxdb_password`, or check them. |
| The app shows as unhealthy | The health check expects the MCP endpoint to answer. Check the **Log** tab for errors. |
