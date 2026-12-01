# MCP Git Server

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
