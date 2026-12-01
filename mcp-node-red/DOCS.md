# MCP Node-RED Server – documentation

This app gives an MCP client, such as Open WebUI, access to Node-RED's admin API: list, read, update and deploy flows, trigger inject nodes and list installed nodes.

## Installation

1. Add this repository: **Settings → Apps → App store → ⋮ → Repositories**, then `https://github.com/Kokbo/ha-apps-mcp`.
2. Install **MCP Node-RED Server**.
3. On the **Configuration** tab, set `api_key` and check `node_red_url` (see below), then start the app.
4. Check the **Log** tab for `MCP Node-RED Streamable HTTP server listening on port 3003`.

## Options

| Option | Default | Description |
|--------|---------|-------------|
| `port` | `3003` | Port on the host for the MCP endpoint. |
| `api_key` | *(empty, required)* | Bearer token clients must send (`Authorization: Bearer <api_key>`). Generate one with `openssl rand -hex 32`. The app refuses to start without it. |
| `node_red_url` | `http://localhost:1880` | Base URL of the Node-RED admin API. |
| `node_red_user` | *(empty)* | Admin user, if Node-RED's `adminAuth` is enabled. |
| `node_red_password` | *(empty)* | Password of that user. |

With a user and password set, the app gets a token via `POST /auth/token` and sends it with every request. Leave both empty if Node-RED has no admin authentication.

## Network

| Port | Description |
|------|-------------|
| `3003/tcp` (or `port`) | MCP Streamable HTTP endpoint at `/mcp` |

This app uses **host networking**: the default `node_red_url` (`http://localhost:1880`) reaches a Node-RED that listens on the Home Assistant host, such as the Node-RED app. That's why the port is set with the `port` option rather than under **Network**.

Clients on the same machine reach the app at `http://localhost:3003/mcp`, other devices at `http://<home-assistant-ip>:3003/mcp`. **Never expose this port to the internet.** The `api_key` is the only thing protecting it, and the tools can change and deploy your flows.

## Data and backups

The app keeps no state of its own. Its backup only contains the options, including the `api_key` and the Node-RED password.

## Open WebUI

In Open WebUI, go to **Admin Panel → Settings → External Tools → + Add Connection**:

| Field | Value |
|-------|-------|
| Type | `MCP (Streamable HTTP)` |
| URL | `http://localhost:3003/mcp` |
| Auth | `Bearer`, key = the app's `api_key` |
| Function Name Filter List | `,` (a single comma) |

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `ERROR: the 'api_key' option is empty` | Set `api_key` and start the app again. |
| Tool calls fail with 401 | The key in Open WebUI differs from `api_key`, or it's empty there. |
| Tools fail with "connection refused" | Node-RED isn't reachable at `node_red_url`. Check the URL and that Node-RED is running. |
| Tools fail with 401 from Node-RED | Node-RED has `adminAuth` enabled: set `node_red_user` and `node_red_password`. |
| The app shows as unhealthy | The health check expects the MCP endpoint to answer. Check the **Log** tab for errors. |
