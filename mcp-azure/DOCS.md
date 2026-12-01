# MCP Azure Server – documentation

This app gives Open WebUI (or any MCP client) access to **Azure** and **Azure DevOps** through Microsoft's official MCP servers:

- **Azure MCP Server** (`@azure/mcp` 3.0.0) on `http://localhost:3005/azure/mcp`
- **Azure DevOps MCP Server** (`@azure-devops/mcp` 2.11.0) for the organization set in `devops_organization` on `http://localhost:3005/devops/mcp`

Both act as **you**: they use the Azure CLI login (`az login`) of your own account. No service principal, client secret or PAT is involved.

## 1. Configure

On the app's **Configuration** tab:

1. Set `api_key` to a long random string, for example the output of `openssl rand -hex 32`. The app won't start without it.
2. Set `devops_organization` to your Azure DevOps organization (the `<org>` in `https://dev.azure.com/<org>`). Leave it empty to disable the Azure DevOps server.
3. Optional: set `tenant` to your Entra tenant ID if your account has access to more than one tenant.
4. Leave `read_only` on `true` unless you really need write access (see Security below).
5. Optional: if your organisation blocks the device-code login (see [Azure DevOps with a personal access token](#azure-devops-with-a-personal-access-token)), set `devops_pat` and turn `azure_enabled` off.

## 2. First start: sign in with a device code

The Home Assistant host has no browser, so the app uses the device-code flow:

1. Start the app and open its **Log** tab.
2. You'll see a line like:
   ```
   To sign in, use a web browser to open the page https://microsoft.com/devicelogin and enter the code ABCD-EFGH to authenticate.
   ```
3. On any device, go to <https://microsoft.com/devicelogin>, enter the code and sign in with your work account. Complete MFA if asked.
4. The log then shows `Logged in to Azure as <you> (tenant ...)`, followed by `[azure] Ready, N tools` and `[devops] Ready, N tools`.

If you don't complete the login within about 15 minutes, the code expires. The app logs this and shows a new code after 30 seconds. It keeps retrying and won't crash-loop.

The token cache is stored in `/data/.azure` (app-private storage). It survives app restarts and updates, and it is included in Home Assistant backups of this app. Treat those backups as sensitive.

### Azure DevOps with a personal access token

If the device-code login fails with **error 53003** ("You cannot access this right now"), Conditional Access blocks it: for example, your organisation blocks the device-code flow or only issues tokens to managed devices. Don't try to work around that policy. If your organisation **allows personal access tokens** (PATs) for Azure DevOps, you can use one for the DevOps server instead:

1. On a device you're allowed to sign in from, open `https://dev.azure.com/<organization>/_usersSettings/tokens` and create a token:
   - **Organization:** only this organization (not "All accessible organizations").
   - **Expiration:** as short as is practical. The app stops working for DevOps when the token expires.
   - **Scopes:** the least you need. For read-only use, for example: *Work Items (Read)*, *Code (Read)*, *Build (Read)*, *Project and Team (Read)*, *Wiki (Read)*.
2. On the app's **Configuration** tab, set `devops_pat` to the token and `devops_organization` to your organization.
3. Turn `azure_enabled` **off**. The Azure MCP Server has no PAT equivalent; it always needs `az login`.
4. Start the app. The log shows `[devops] Authentication: personal access token` and `[devops] Ready, N tools`, and no device code. Only `/devops/mcp` is served.

Notes:
- If `azure_enabled` stays on, the app still asks for the device-code login (for the Azure server) and only DevOps uses the PAT.
- Your organisation's PAT policies still apply: an admin can restrict PAT creation, scopes and lifetime. With *IP Conditional Access policy validation* turned on in Azure DevOps, calls from a blocked IP address are refused even with a valid PAT.
- The PAT's scopes are the real limit on what the model can do. `read_only` still hides tools that aren't annotated as read-only, but scope the token as if it weren't there.
- To rotate or revoke the token, change or clear `devops_pat` and restart the app, and revoke the old token in Azure DevOps.

## 3. Add the tool servers in Open WebUI

The app doesn't use host networking. Home Assistant publishes port 3005 on the host, so a client on the same machine reaches it on `localhost`, and other devices on your network at `http://<home-assistant-ip>:3005/...`. To use another host port, change it under **Network** on the app's **Configuration** tab.

In Open WebUI go to **Admin Panel → Settings → External Tools** (older versions: **Settings → Tools**) → **+ Add Connection**, and add **two** connections:

| Field | Azure | Azure DevOps |
|-------|-------|--------------|
| **Type** | `MCP (Streamable HTTP)` | `MCP (Streamable HTTP)` |
| **URL** | `http://localhost:3005/azure/mcp` | `http://localhost:3005/devops/mcp` |
| **Auth** | `Bearer`, key = your `api_key` | `Bearer`, key = your `api_key` |
| **Function Name Filter List** | `,` | `,` |

Notes:
- The bearer key must be filled in. With an empty bearer, Open WebUI's "Verify connection" can still succeed, but tool calls will fail with 401.
- An empty Function Name Filter List exposes **no** tools in Open WebUI. A single `,` exposes all of them (see the root README).

Then, for the model(s) you want to use with these tools: **Workspace → Models → edit → Advanced Params → Function Calling → `Native`**. Enable the two tool servers for the model or in the chat.

Try: *"List my Azure subscriptions"* or *"Show my open work items in project MyProject"*.

## 4. When the login expires

Azure refresh tokens normally stay valid for a long time (rolling up to 90 days), but your organisation's Conditional Access policies, a password change or a revoked session can end the login sooner. Tool calls then fail with authentication errors.

To sign in again, **restart the app** and follow step 2. If no valid token is found at startup, a new device code appears in the log.

To sign out completely or switch accounts, stop the app, uninstall and reinstall it (this wipes `/data`). Alternatively, set a different `tenant` and restart.

## 5. Security

- **Read-only by default.** With `read_only: true`, the Azure MCP Server runs with `--read-only`, and the Azure DevOps server only exposes tools that Microsoft annotates as read-only (`readOnlyHint: true`). Some "read-only" tools can still return sensitive data, such as repository contents and pipeline logs.
- **The PAT is a secret.** `devops_pat` is stored in the app's options and included in Home Assistant backups of this app, just like the `/data/.azure` token cache. The app passes it only to the Azure DevOps MCP Server, which sends it only over HTTPS to `dev.azure.com`.
- **It acts as you.** Every call runs with **all** permissions of the signed-in account in Azure and Azure DevOps (with a PAT: the token's scopes). If you set `read_only: false`, the model can create, change and delete resources, work items, branches, pipelines, and so on, wherever *you* can.
- **Never expose port 3005 to the internet.** The port is reachable from your LAN, and the `api_key` is the only thing protecting it. Don't forward it on your router or publish it through a reverse proxy or tunnel. Use a long random `api_key`, and change it if it ever leaks.
- Anyone who can open the app's Log tab during a login can see the device code. The code is only useful for a few minutes, and only to someone who can also sign in as you.

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `ERROR: the 'api_key' option is empty` | Set `api_key` and start again. |
| Tools return "not available right now" | The upstream is starting, restarting or waiting for login. Check the log. |
| Azure DevOps tools fail with 401/403 | Make sure your account has access to `https://dev.azure.com/<organization>`. If you have several tenants, set `tenant`. |
| No tools visible in Open WebUI | Set the Function Name Filter List to `,`, check the bearer key, and set Function Calling to Native. |
| A tool call fails with "Connection closed", and the log shows `[devops] Upstream exited (...)` | The upstream MCP server stopped during the call. The app restarts it after 15 seconds. `signal SIGKILL` usually means the host ran out of memory. Check the Home Assistant **Host** log for `Out of memory`. An `exit code` other than 0 with an error just above it points to a bug in the upstream server. |
| `search_code` returns fewer results than asked | The app caps `top` at 5 for `search_code`. That tool downloads the full content of every matching file (Git LFS included), and large repositories can otherwise take the DevOps server down. Use `skip` to page through more results. The log shows `[devops] search_code: capped top …` when this happens. |
| The model provider reports "prompt is too long", or a result ends with "the app truncated this result" | A tool returned more text than fits in the model's context (e.g. `search_code` with large files, or a long build log). The app cuts every tool result off at `max_result_chars` (default 100,000 characters, about 25–30k tokens) and tells the model. The log shows `[<server>] <tool>: result truncated …`. Lower `max_result_chars` for models with a small context window. A chat that already contains an oversized result stays broken, so start a new chat. |
