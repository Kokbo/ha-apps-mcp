# Changelog

## 1.2.0

- **Breaking:** no longer uses host networking, and the `port` option is gone. The port inside the app is fixed at 3005; change the port on the host under **Network** if needed. Clients keep using `http://localhost:3005/...`.
- Health check: Home Assistant now shows whether the app is healthy (Docker `HEALTHCHECK`). It stays healthy while the device-code login is pending, so the watchdog doesn't restart the app mid-login.
- The `devops_organization` and `tenant` values no longer appear in the log, including the Azure DevOps server's own output.
- Builds from a lockfile (`npm ci`), and the base image is pinned by digest.
- Runs under Docker's init process (`init: false` removed), which cleans up finished child processes such as `az`.
- A missing or malformed options file now stops the app with a clear message.
- Option names and descriptions on the Configuration tab (`translations/en.yaml`).
- Messages to the model and in the log say "app" instead of "addon" (Home Assistant renamed add-ons to apps).

## 1.1.2

- Limit the size of every tool result passed to the client: text beyond `max_result_chars` (new optional option, default 100,000 characters) is cut off, and the result ends with a note telling the model to narrow its query. A `search_code` call returned about 15 MB (4.2 million tokens) of file content, more than any model's context window. The log shows `<tool>: result truncated …`, and the active limit at startup.

## 1.1.1

- Cap `top` at 5 for the Azure DevOps `search_code` tool, and show the limit in its schema. `search_code` downloads the full content of every result file (Git LFS included), and a call with `top: 20` made the DevOps server exit. If a call was capped, the result says so.
- The log now says how an upstream server stopped: `Upstream exited (exit code N)` or `(signal SIGKILL)`.
- "Not available right now" no longer mentions an Azure login when nothing needs one (Azure DevOps with a PAT).

## 1.1.0

- New option `devops_pat`: the Azure DevOps MCP Server can use a personal access token instead of `az login` (`--authentication pat`). Useful when Conditional Access blocks the device-code login but your organisation allows PATs.
- New option `azure_enabled` (default `true`): turn it off to run only the Azure DevOps server. With `azure_enabled: false` and a `devops_pat`, the addon skips `az login` entirely.

## 1.0.1

- Fix the build: `@azure-devops/mcp` 2.11.1 was never published (only nightlies), so `npm install` failed. Pin the latest stable release, 2.11.0.
- Fix startup: install `libicu72`. Without it the Azure MCP Server (`azmcp server start`) aborted with "Couldn't find a valid ICU package".

## 1.0.0

- Initial release.
- Azure MCP Server `@azure/mcp` 3.0.0 (`azmcp server start`, Azure CLI credential, `--read-only` by default).
- Azure DevOps MCP Server `@azure-devops/mcp` 2.11.1 (`--authentication azcli`, read-only tool filtering by default).
- Azure CLI 2.93.0 with the `azure-devops` extension; device-code login with persistent token cache in `/data/.azure`.
- Streamable HTTP endpoints `/azure/mcp` and `/devops/mcp` on port 3005, protected by `api_key`.
