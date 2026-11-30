# MCP Git Server – documentation

This app gives an MCP client, such as Open WebUI, git operations (status, diff, add, commit, push, log) on a repository in your Home Assistant configuration folder.

## Installation

1. Add this repository: **Settings → Apps → App store → ⋮ → Repositories**, then `https://github.com/Kokbo/ha-apps-mcp`.
2. Install **MCP Git Server**.
3. On the **Configuration** tab, set `api_key` (see below), then start the app.
4. Check the **Log** tab for `MCP Git Streamable HTTP server listening on port 3002`.

## Options

| Option | Default | Description |
|--------|---------|-------------|
| `api_key` | *(empty, required)* | Bearer token clients must send (`Authorization: Bearer <api_key>`). Generate one with `openssl rand -hex 32`. The app refuses to start without it. |
| `repo_path` | `/config` | Path of the git repository inside the app. |
| `ssh_key_path` | `/config/.ssh/id_rsa` | Private key for `git push` over SSH, as a path inside the app. |

## SSH key for push

`git_push` uses the key at `ssh_key_path`. Make sure it exists and is only readable by its owner:

```bash
chmod 600 /config/.ssh/id_rsa
```

Add the matching public key to your GitHub or GitLab account. The app currently connects with `StrictHostKeyChecking=no`, so it doesn't verify the server's host key.

## Network

| Port | Description |
|------|-------------|
| `3002/tcp` | MCP Streamable HTTP endpoint at `/mcp` |

The app doesn't use host networking. Home Assistant publishes the port on the host, so a client on the same machine reaches it at `http://localhost:3002/mcp`, and other devices on your network at `http://<home-assistant-ip>:3002/mcp`. To use another host port, change it under **Network** on the app's **Configuration** tab.

**Never expose this port to the internet.** The `api_key` is the only thing protecting it, and the tools can commit and push.

## Data and backups

- `/config` is your Home Assistant configuration folder, mapped read/write.
- The app keeps no state of its own. Its backup only contains the options, including the `api_key`. Your SSH key lives in `/config` and is part of Home Assistant's own backup.

## Open WebUI

In Open WebUI, go to **Admin Panel → Settings → External Tools → + Add Connection**:

| Field | Value |
|-------|-------|
| Type | `MCP (Streamable HTTP)` |
| URL | `http://localhost:3002/mcp` |
| Auth | `Bearer`, key = the app's `api_key` |
| Function Name Filter List | `,` (a single comma) |

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `ERROR: the 'api_key' option is empty` | Set `api_key` and start the app again. |
| Tool calls fail with 401 | The key in Open WebUI differs from `api_key`, or it's empty there. |
| `git_push` fails with "Permission denied (publickey)" | Check `ssh_key_path`, the key's permissions (`chmod 600`) and that the public key is added to your git host. |
| "not a git repository" | `repo_path` must point to a folder that contains `.git`. |
| The app shows as unhealthy | The health check expects the MCP endpoint to answer. Check the **Log** tab for errors. |
