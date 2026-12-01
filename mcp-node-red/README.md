# MCP Node-RED Server

[![Version][version-badge]](./CHANGELOG.md)
![aarch64][aarch64-shield]
![amd64][amd64-shield]

Home Assistant app for managing Node-RED flows via a Streamable HTTP MCP server.

## What it does

Custom MCP server that calls the Node-RED admin HTTP API and exposes flow management as MCP tools, served over **MCP Streamable HTTP** directly — no `supergateway`, no stdio bridge. The server uses `@modelcontextprotocol/sdk`'s native `StreamableHTTPServerTransport` mounted on an Express HTTP server at `/mcp`. It only advertises the `tools` server capability, so it never issues `roots/list` requests to the client.

**Available MCP tools:**

| Tool | Description |
|------|-------------|
| `list_flows` | List all flow tabs (id, label, type, disabled) |
| `get_flow(id)` | Get full JSON for a specific flow tab |
| `update_flow(id, flow_json)` | Replace a flow tab with new JSON |
| `deploy(type)` | Deploy flows (`full`, `nodes`, or `flows`) |
| `inject_node(node_id)` | Trigger an inject node |
| `get_nodes` | List all installed node types |

## Documentation

Installation, options, network, backups, the Open WebUI connection and troubleshooting are in [DOCS.md](./DOCS.md), which Home Assistant also shows on the app's **Documentation** tab.

[version-badge]: https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FKokbo%2Fha-apps-mcp%2Fmain%2Fmcp-node-red%2Fconfig.yaml&query=%24.version&label=version
[aarch64-shield]: https://img.shields.io/badge/aarch64-yes-green.svg
[amd64-shield]: https://img.shields.io/badge/amd64-yes-green.svg
