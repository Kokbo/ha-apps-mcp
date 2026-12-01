# MCP InfluxDB Server

[![Version][version-badge]](./CHANGELOG.md)
![aarch64][aarch64-shield]
![amd64][amd64-shield]

Home Assistant app for querying InfluxDB 1.8.x via a Streamable HTTP MCP server.

## What it does

Custom MCP server (Python) that calls the InfluxDB HTTP API directly using raw HTTP requests — no InfluxDB client library — for maximum compatibility with InfluxDB 1.8.x.

The server is served over **MCP Streamable HTTP** directly via the official Python `mcp` SDK (`FastMCP.streamable_http_app()`) mounted at `/mcp` on uvicorn — no `supergateway`, no stdio bridge. It only advertises the `tools` server capability and never issues `roots/list` requests to the client.

**Available MCP tools:**

| Tool | Description |
|------|-------------|
| `query(q, database)` | Run a raw InfluxQL query, return JSON results |
| `list_measurements(database)` | Run `SHOW MEASUREMENTS`, return list |
| `list_databases()` | Run `SHOW DATABASES`, return list |
| `get_recent(measurement, field, n, database)` | Get last `n` values of `field` from `measurement` as `[{time, value}]` |

All tools default `database` to the configured `influxdb_database`.

## Documentation

Installation, options, network, backups, the Open WebUI connection and troubleshooting are in [DOCS.md](./DOCS.md), which Home Assistant also shows on the app's **Documentation** tab.

[version-badge]: https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FKokbo%2Fha-apps-mcp%2Fmain%2Fmcp-influxdb%2Fconfig.yaml&query=%24.version&label=version
[aarch64-shield]: https://img.shields.io/badge/aarch64-yes-green.svg
[amd64-shield]: https://img.shields.io/badge/amd64-yes-green.svg
