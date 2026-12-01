# Home Assistant App Repository: MCP Apps

[![CI][ci-badge]][ci]
![aarch64][aarch64-shield]
![amd64][amd64-shield]
[![License: MIT][license-badge]](./LICENSE)

[![Open your Home Assistant instance and show the add app repository dialog with a specific repository URL pre-filled.](https://my.home-assistant.io/badges/supervisor_add_addon_repository.svg)](https://my.home-assistant.io/redirect/supervisor_add_addon_repository/?repository_url=https%3A%2F%2Fgithub.com%2FKokbo%2Fha-apps-mcp)

[Model Context Protocol](https://modelcontextprotocol.io) (MCP) servers as Home Assistant apps. They give an MCP client, such as Open WebUI, access to your configuration files, git, Node-RED, InfluxDB and Azure / Azure DevOps. They complement [ha-mcp](https://github.com/home-assistant-libs/ha-mcp), which covers Home Assistant's own API.

## Apps

| App | Version | Port | What it does |
|-----|---------|------|--------------|
| [MCP Filesystem Server](./mcp-filesystem/) | [![mcp-filesystem][v-filesystem]](./mcp-filesystem/CHANGELOG.md) | 3001 | Read and write files under `/config` |
| [MCP Git Server](./mcp-git/) | [![mcp-git][v-git]](./mcp-git/CHANGELOG.md) | 3002 | Git status, diff, add, commit, push and log on `/config` |
| [MCP Node-RED Server](./mcp-node-red/) | [![mcp-node-red][v-node-red]](./mcp-node-red/CHANGELOG.md) | 3003 | List, read, update and deploy Node-RED flows |
| [MCP InfluxDB Server](./mcp-influxdb/) | [![mcp-influxdb][v-influxdb]](./mcp-influxdb/CHANGELOG.md) | 3004 | InfluxQL queries on InfluxDB 1.8.x |
| [MCP Azure Server](./mcp-azure/) | [![mcp-azure][v-azure]](./mcp-azure/CHANGELOG.md) | 3005 | Microsoft's Azure and Azure DevOps MCP servers, signed in with `az login` or an Azure DevOps PAT |

Each app is a **Streamable HTTP MCP server** protected by a bearer `api_key`. All apps run on aarch64 (such as the Home Assistant Yellow) and amd64, and Home Assistant builds them on the device.

## Installation

### From this repository

1. Click the button above, or go to **Settings → Apps → App store → ⋮ → Repositories** and add `https://github.com/Kokbo/ha-apps-mcp`.
2. Install the apps you want. Each one is independent.
3. Set the app's `api_key` on its **Configuration** tab (for example `openssl rand -hex 32`) and start it.

### As a local app

To try changes before they're published, copy an app's folder (for example `mcp-filesystem/`) into the `/addons/` folder of your Home Assistant, for instance with the Samba or SSH app. Then go to **Settings → Apps → App store → ⋮ → Check for updates**; the app appears under **Local apps**.

## Configuration

Every app documents its options, network, backups and troubleshooting in its `DOCS.md`, which Home Assistant also shows on the app's **Documentation** tab:
[mcp-filesystem](./mcp-filesystem/DOCS.md) ·
[mcp-git](./mcp-git/DOCS.md) ·
[mcp-node-red](./mcp-node-red/DOCS.md) ·
[mcp-influxdb](./mcp-influxdb/DOCS.md) ·
[mcp-azure](./mcp-azure/DOCS.md)

**Never expose these ports to the internet.** They're reachable from your LAN, and the `api_key` is the only thing protecting them.

### Open WebUI

Add each app as a tool server under **Admin Panel → Settings → External Tools → + Add Connection** (older versions: **Settings → Tools**):

```
http://localhost:3001/mcp          # mcp-filesystem
http://localhost:3002/mcp          # mcp-git
http://localhost:3003/mcp          # mcp-node-red
http://localhost:3004/mcp          # mcp-influxdb
http://localhost:3005/azure/mcp    # mcp-azure (Azure)
http://localhost:3005/devops/mcp   # mcp-azure (Azure DevOps)
```

The defaults are subtly wrong in ways that look like they work:

| Field | Value | Why |
|-------|-------|-----|
| **Type** | `MCP (Streamable HTTP)` | The apps speak MCP Streamable HTTP, not OpenAPI or the legacy SSE transport. |
| **URL** | `http://localhost:<port>/mcp` | The ports are published on the Home Assistant host, so a client on the same machine reaches them on `localhost`. The path is required. |
| **Auth** | `Bearer`, key = the app's `api_key` | Make sure the key is filled in. With an empty key, **Verify Connection** can still succeed, but tool calls fail with 401 ([discussion #19821](https://github.com/open-webui/open-webui/discussions/19821), [issue #19813](https://github.com/open-webui/open-webui/issues/19813)). |
| **Function Name Filter List** | a single comma `,` | Open WebUI treats an empty list as "expose nothing". A bare `,` exposes all tools. |

Then set **Function Calling** to `Native` for the model (**Workspace → Models → edit → Advanced Params**) and enable the tool servers for it.

`mcp-filesystem` sees your configuration folder as `/config`: refer to files as `/config/configuration.yaml`, not `/homeassistant/...`.

## Updates and releases

- Each app has its own [SemVer](https://semver.org) version in its `config.yaml`. Home Assistant offers an update whenever it changes, and shows the app's `CHANGELOG.md` in the update dialog.
- Every change that ships comes with a version bump and a changelog entry; CI checks this on every pull request.
- [Renovate](https://docs.renovatebot.com) keeps base images and dependencies current. After a Renovate update is merged, a workflow bumps the patch version and adds the changelog entry.
- Each new version gets a tag `<app>-v<version>` (for example `mcp-azure-v1.2.0`) and a [GitHub release](https://github.com/Kokbo/ha-apps-mcp/releases) with its changelog entry.

## Security

Report vulnerabilities privately, as described in [SECURITY.md](./SECURITY.md).

## License

[MIT](./LICENSE)

[ci-badge]: https://github.com/Kokbo/ha-apps-mcp/actions/workflows/ci.yml/badge.svg?branch=main
[ci]: https://github.com/Kokbo/ha-apps-mcp/actions/workflows/ci.yml
[aarch64-shield]: https://img.shields.io/badge/aarch64-yes-green.svg
[amd64-shield]: https://img.shields.io/badge/amd64-yes-green.svg
[license-badge]: https://img.shields.io/badge/license-MIT-blue.svg
[v-filesystem]: https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FKokbo%2Fha-apps-mcp%2Fmain%2Fmcp-filesystem%2Fconfig.yaml&query=%24.version&label=mcp-filesystem
[v-git]: https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FKokbo%2Fha-apps-mcp%2Fmain%2Fmcp-git%2Fconfig.yaml&query=%24.version&label=mcp-git
[v-node-red]: https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FKokbo%2Fha-apps-mcp%2Fmain%2Fmcp-node-red%2Fconfig.yaml&query=%24.version&label=mcp-node-red
[v-influxdb]: https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FKokbo%2Fha-apps-mcp%2Fmain%2Fmcp-influxdb%2Fconfig.yaml&query=%24.version&label=mcp-influxdb
[v-azure]: https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FKokbo%2Fha-apps-mcp%2Fmain%2Fmcp-azure%2Fconfig.yaml&query=%24.version&label=mcp-azure
