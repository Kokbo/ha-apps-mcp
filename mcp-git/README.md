# MCP Git Server

[![Version][version-badge]](./CHANGELOG.md)
![aarch64][aarch64-shield]
![amd64][amd64-shield]

Home Assistant app exposing git operations on `/config` via a Streamable HTTP MCP server.

## What it does

Custom MCP server built with `simple-git` (Node.js) that exposes git operations on a local repository as MCP tools, served over **MCP Streamable HTTP** directly — no `supergateway`, no stdio bridge. The server uses `@modelcontextprotocol/sdk`'s native `StreamableHTTPServerTransport` mounted on an Express HTTP server at `/mcp`. It only advertises the `tools` server capability, so it never issues `roots/list` requests to the client.

**Available MCP tools:**

| Tool | Description |
|------|-------------|
| `git_status` | Show working tree status |
| `git_diff` | Show unstaged changes |
| `git_add` | Stage all changes (`git add -A`) |
| `git_commit(message)` | Commit staged changes |
| `git_push` | Push to remote via SSH |
| `git_log(n)` | Show last `n` commits (default 10) |

## Documentation

Installation, options, network, backups, the Open WebUI connection and troubleshooting are in [DOCS.md](./DOCS.md), which Home Assistant also shows on the app's **Documentation** tab.

[version-badge]: https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FKokbo%2Fha-apps-mcp%2Fmain%2Fmcp-git%2Fconfig.yaml&query=%24.version&label=version
[aarch64-shield]: https://img.shields.io/badge/aarch64-yes-green.svg
[amd64-shield]: https://img.shields.io/badge/amd64-yes-green.svg
