# MCP Filesystem Server

[![Version][version-badge]](./CHANGELOG.md)
![aarch64][aarch64-shield]
![amd64][amd64-shield]

Home Assistant app exposing read/write access to `/config` via a Streamable HTTP MCP server.

## What it does

Runs the official `@modelcontextprotocol/server-filesystem` (^2026.1.14) package and exposes it directly over **MCP Streamable HTTP** on `/mcp` — no `supergateway`, no stdio bridge on the wire. A small in-process Node.js proxy forwards `tools/list` and `tools/call` between the HTTP transport and the upstream filesystem server, and explicitly avoids advertising the `roots` client capability so the upstream server never issues `roots/list` requests.

**Available MCP tools** (provided by `server-filesystem` 2026.1.14):

| Tool | Notes |
|------|-------|
| `read_text_file` | Read a text file (`head`/`tail` supported) |
| `read_media_file` | Read an image/audio file as base64 |
| `read_multiple_files` | Read multiple files in one call |
| `write_file` | Create/overwrite a file |
| `edit_file` | Apply line-based edits with optional `dryRun` |
| `create_directory` | Create directory (recursive) |
| `list_directory` | List directory entries |
| `list_directory_with_sizes` | List with sizes, sortable |
| `directory_tree` | Recursive JSON tree |
| `move_file` | Move/rename a file or directory |
| `search_files` | Glob-style recursive search |
| `get_file_info` | File metadata |
| `list_allowed_directories` | Show the configured roots |

The legacy `read_file` tool is also exposed (deprecated alias for `read_text_file`).

## Documentation

Installation, options, network, backups, the Open WebUI connection and troubleshooting are in [DOCS.md](./DOCS.md), which Home Assistant also shows on the app's **Documentation** tab.

[version-badge]: https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FKokbo%2Fha-apps-mcp%2Fmain%2Fmcp-filesystem%2Fconfig.yaml&query=%24.version&label=version
[aarch64-shield]: https://img.shields.io/badge/aarch64-yes-green.svg
[amd64-shield]: https://img.shields.io/badge/amd64-yes-green.svg
