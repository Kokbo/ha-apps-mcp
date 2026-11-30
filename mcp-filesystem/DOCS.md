# MCP Filesystem Server – documentation

This app gives an MCP client, such as Open WebUI, read and write access to your Home Assistant configuration folder through the official MCP filesystem server.

## Installation

1. Add this repository: **Settings → Apps → App store → ⋮ → Repositories**, then `https://github.com/Kokbo/ha-apps-mcp`.
2. Install **MCP Filesystem Server**.
3. On the **Configuration** tab, set `api_key` (see below), then start the app.
4. Check the **Log** tab for `MCP Filesystem Streamable HTTP server listening on port 3001`.

## Options

| Option | Default | Description |
|--------|---------|-------------|
| `api_key` | *(empty, required)* | Bearer token clients must send (`Authorization: Bearer <api_key>`). Generate one with `openssl rand -hex 32`. The app refuses to start without it. |
| `allowed_paths` | `/config` | Directories the MCP tools may read and write, as paths inside the app. They must exist inside the app; only `/config` is mapped. |

## Network

| Port | Description |
|------|-------------|
| `3001/tcp` | MCP Streamable HTTP endpoint at `/mcp` |

The app doesn't use host networking. Home Assistant publishes the port on the host, so a client on the same machine reaches it at `http://localhost:3001/mcp`, and other devices on your network at `http://<home-assistant-ip>:3001/mcp`. To use another host port, change it under **Network** on the app's **Configuration** tab.

**Never expose this port to the internet.** The `api_key` is the only thing protecting it, and the tools can change any file in your configuration.

## Data and backups

- `/config` is your Home Assistant configuration folder, mapped read/write.
- The app keeps no state of its own. Its backup only contains the options, including the `api_key`.

## Open WebUI

In Open WebUI, go to **Admin Panel → Settings → External Tools → + Add Connection**:

| Field | Value |
|-------|-------|
| Type | `MCP (Streamable HTTP)` |
| URL | `http://localhost:3001/mcp` |
| Auth | `Bearer`, key = the app's `api_key` |
| Function Name Filter List | `,` (a single comma) |

Refer to files as `/config/configuration.yaml`, not `/homeassistant/...`: the app only sees its own `/config`.

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `ERROR: the 'api_key' option is empty` | Set `api_key` and start the app again. |
| Tool calls fail with 401 | The key in Open WebUI differs from `api_key`, or it's empty there. |
| Tools are connected but none appear | Set the Function Name Filter List to `,` and Function Calling to Native. |
| "Access denied - path outside allowed directories" | Use a path under one of the `allowed_paths`, starting with `/config`. |
| The app shows as unhealthy | The health check expects the MCP endpoint to answer. Check the **Log** tab for errors. |
