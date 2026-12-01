import { Server } from '@modelcontextprotocol/sdk/server/index.js';
import { StreamableHTTPServerTransport } from '@modelcontextprotocol/sdk/server/streamableHttp.js';
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js';
import {
  CallToolRequestSchema,
  ListToolsRequestSchema,
  isInitializeRequest,
} from '@modelcontextprotocol/sdk/types.js';
import { randomUUID, createHash, timingSafeEqual } from 'crypto';
import { readFileSync } from 'fs';
import { fileURLToPath } from 'url';
import { dirname, resolve } from 'path';
import express from 'express';

const __dirname = dirname(fileURLToPath(import.meta.url));
const PKG = JSON.parse(readFileSync(resolve(__dirname, '..', 'package.json'), 'utf8'));
const VERSION = PKG.version;

// Fail loudly on a missing or malformed options file. The parser's message is
// left out on purpose: it can quote option values.
function readOptions() {
  try {
    return JSON.parse(readFileSync('/data/options.json', 'utf8'));
  } catch (error) {
    const reason = error instanceof SyntaxError ? 'invalid JSON' : (error.code ?? 'read error');
    console.error(`ERROR: could not read /data/options.json (${reason}). Check the app's Configuration tab.`);
    process.exit(1);
  }
}

const config = readOptions();
// Fixed container port; change the host port under the app's Network settings.
const PORT = 3005;
const API_KEY = String(config.api_key ?? '');
const READ_ONLY = config.read_only !== false;
const TENANT = String(config.tenant ?? '').trim();
const AZURE_ENABLED = config.azure_enabled !== false;
const DEVOPS_ORG = String(config.devops_organization ?? '').trim();
const DEVOPS_PAT = String(config.devops_pat ?? '').trim();
const DEVOPS_PROJECTS = Array.isArray(config.devops_projects)
  ? config.devops_projects.map(p => String(p).trim()).filter(Boolean)
  : [];
// Largest tool result (in characters) passed on to the client. A single
// search_code call returned ~15 MB of file content, far more than any
// model's context window.
const DEFAULT_MAX_RESULT_CHARS = 100_000;
const MAX_RESULT_CHARS = Number.isInteger(config.max_result_chars) && config.max_result_chars > 0
  ? config.max_result_chars
  : DEFAULT_MAX_RESULT_CHARS;

if (!API_KEY) {
  console.error('api_key is not set; refusing to start an unauthenticated endpoint.');
  process.exit(1);
}

if (!AZURE_ENABLED && !DEVOPS_ORG) {
  console.error('azure_enabled is off and devops_organization is empty: there is nothing to serve.');
  process.exit(1);
}

// Option values that must not reach the log (people share logs when asking
// for help). Applied to our own lines that could contain them and to the
// upstream servers' output, which logs the organization itself.
const escapeRegExp = s => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const REDACTIONS = [
  [DEVOPS_ORG, '<devops_organization>'],
  [TENANT, '<tenant>'],
]
  .filter(([value]) => value.length > 0)
  .map(([value, name]) => [new RegExp(escapeRegExp(value), 'gi'), name]);

function redact(text) {
  return REDACTIONS.reduce((out, [pattern, name]) => out.replace(pattern, name), text);
}

// Copy a stream to `target` line by line, redacted.
function pipeRedacted(stream, target) {
  let buffer = '';
  stream.setEncoding('utf8');
  stream.on('data', chunk => {
    buffer += chunk;
    let newline;
    while ((newline = buffer.indexOf('\n')) !== -1) {
      target.write(redact(buffer.slice(0, newline + 1)));
      buffer = buffer.slice(newline + 1);
    }
  });
  stream.on('end', () => {
    if (buffer) target.write(redact(buffer));
    buffer = '';
  });
}

const BIN_DIR = '/app/node_modules/.bin';
const UPSTREAM_RESTART_DELAY_MS = 15_000;
const TOOL_CALL_TIMEOUT_MS = 5 * 60_000;
// search_code downloads the full content of every result file (Git LFS
// included) into memory, so a large `top` can take the DevOps server down.
const SEARCH_CODE_MAX_TOP = 5;

const sleep = ms => new Promise(r => setTimeout(r, ms));

// Keep the text of a tool result within MAX_RESULT_CHARS. Text items and
// embedded text resources share one budget; once it's used up, later text
// is dropped. Returns the original and kept sizes, or null if nothing was cut.
function truncateResult(result) {
  if (!Array.isArray(result?.content)) return null;
  const textOf = item => (item?.type === 'text' ? item.text : item?.type === 'resource' ? item.resource?.text : undefined);
  const total = result.content.reduce((sum, item) => sum + (typeof textOf(item) === 'string' ? textOf(item).length : 0), 0);
  if (total <= MAX_RESULT_CHARS) return null;

  let budget = MAX_RESULT_CHARS;
  const content = [];
  for (const item of result.content) {
    const text = textOf(item);
    if (typeof text !== 'string') {
      content.push(item);
      continue;
    }
    if (budget <= 0) continue;
    const kept = text.slice(0, budget);
    budget -= kept.length;
    content.push(item.type === 'text' ? { ...item, text: kept } : { ...item, resource: { ...item.resource, text: kept } });
  }
  result.content = content;
  // structuredContent repeats the full payload; drop it rather than pass it on uncut.
  delete result.structuredContent;
  return { total, kept: MAX_RESULT_CHARS };
}

const formatCount = n => n.toLocaleString('en-US');

function errorResult(text) {
  return { isError: true, content: [{ type: 'text', text }] };
}

// One stdio MCP server (spawned as a subprocess) proxied onto its own
// Streamable HTTP endpoint. Same approach as mcp-filesystem, plus automatic
// restart if the upstream process dies.
class Upstream {
  constructor(opts) {
    Object.assign(this, opts);
    this.client = null;
    this.tools = [];
    this.sessions = new Map();
    this.stopped = false;
  }

  async run() {
    while (!this.stopped) {
      try {
        await this.connect();
        return;
      } catch (error) {
        console.error(`[${this.id}] Failed to start upstream: ${error?.message ?? error}. Retrying in ${UPSTREAM_RESTART_DELAY_MS / 1000}s`);
        await sleep(UPSTREAM_RESTART_DELAY_MS);
      }
    }
  }

  async connect() {
    console.log(redact(`[${this.id}] Starting ${this.command} ${this.args.join(' ')}`));
    // Empty client capabilities: upstream never issues roots/list etc.
    const client = new Client(
      { name: `mcp-azure-proxy-${this.id}`, version: VERSION },
      { capabilities: {} },
    );
    const transport = new StdioClientTransport({
      command: this.command,
      args: this.args,
      // Pass the full environment: the SDK's default env would drop
      // AZURE_CONFIG_DIR, which the Azure CLI credential needs.
      env: this.env,
      stderr: 'pipe',
    });
    pipeRedacted(transport.stderr, process.stderr);

    // The SDK discards the exit code and signal; keep them so the log says
    // how the upstream stopped (SIGKILL usually means the kernel's OOM killer).
    let exitStatus;
    try {
      await client.connect(transport);
      transport._process?.once('exit', (code, signal) => {
        exitStatus = signal ? `signal ${signal}` : `exit code ${code}`;
      });
      this.tools = await this.fetchTools(client);
      this.client = client;
    } catch (error) {
      await client.close().catch(() => {});
      throw error;
    }

    client.fallbackNotificationHandler = async notification => {
      if (notification?.method === 'notifications/tools/list_changed') {
        await this.refreshTools();
      }
    };
    client.onclose = () => {
      if (this.client !== client) return;
      this.client = null;
      this.tools = [];
      this.broadcastToolListChanged();
      if (this.stopped) return;
      console.error(`[${this.id}] Upstream exited (${exitStatus ?? 'exit status unknown'}); restarting in ${UPSTREAM_RESTART_DELAY_MS / 1000}s`);
      setTimeout(() => this.run(), UPSTREAM_RESTART_DELAY_MS);
    };

    console.log(`[${this.id}] Ready, ${this.tools.length} tools: ${this.tools.map(t => t.name).join(', ')}`);
    this.broadcastToolListChanged();
  }

  async fetchTools(client) {
    const all = [];
    let cursor;
    do {
      const page = await client.listTools(cursor ? { cursor } : undefined);
      all.push(...page.tools);
      cursor = page.nextCursor;
    } while (cursor);

    let visible = all;
    if (this.filterTool) {
      visible = all.filter(this.filterTool);
      if (visible.length !== all.length) {
        console.log(`[${this.id}] read_only: hiding ${all.length - visible.length} of ${all.length} tools not annotated readOnlyHint=true`);
      }
    }
    return visible.map(tool => this.withArgLimits(tool));
  }

  // Advertise argument caps in the schema so clients ask within them.
  withArgLimits(tool) {
    const limits = this.argLimits?.[tool.name];
    const props = tool.inputSchema?.properties;
    if (!limits || !props) return tool;
    const properties = { ...props };
    for (const [key, max] of Object.entries(limits)) {
      if (!properties[key]) continue;
      properties[key] = {
        ...properties[key],
        maximum: max,
        description: `${properties[key].description ?? ''} (at most ${max} in this app)`.trim(),
      };
    }
    return { ...tool, inputSchema: { ...tool.inputSchema, properties } };
  }

  async refreshTools() {
    if (!this.client) return;
    try {
      this.tools = await this.fetchTools(this.client);
      this.broadcastToolListChanged();
    } catch (error) {
      console.error(`[${this.id}] Failed to refresh tool list:`, error);
    }
  }

  broadcastToolListChanged() {
    for (const { server } of this.sessions.values()) {
      Promise.resolve()
        .then(() => server.sendToolListChanged())
        .catch(() => {});
    }
  }

  stop() {
    this.stopped = true;
    this.client?.close().catch(() => {});
  }
}

const readOnlyNote = READ_ONLY
  ? 'The app runs in read-only mode: tools that create, modify or delete anything are disabled.'
  : 'Write operations are ENABLED and run with all permissions of the signed-in user: always confirm with the user before creating, modifying or deleting anything.';

const upstreams = [];

if (AZURE_ENABLED) {
  const azureArgs = ['server', 'start'];
  if (READ_ONLY) azureArgs.push('--read-only');

  upstreams.push(new Upstream({
    id: 'azure',
    label: 'Azure MCP Server',
    serverName: 'mcp-azure',
    command: `${BIN_DIR}/azmcp`,
    args: azureArgs,
    env: { ...process.env, AZURE_TOKEN_CREDENTIALS: 'AzureCliCredential' },
    needsAzLogin: true,
    // Azure MCP enforces read-only itself via --read-only.
    filterTool: null,
    instructions: [
      "Provides Azure tools (Microsoft's Azure MCP Server) acting as the user signed in with az login on the Home Assistant host.",
      'Use them to inspect subscriptions, resource groups, resources, monitoring data, storage, Key Vault metadata and other Azure services.',
      readOnlyNote,
      'Prefer these tools over any general-purpose shell or code-execution tool for Azure questions.',
    ].join(' '),
  }));
} else {
  console.log('[azure] azure_enabled is off; Azure MCP server disabled.');
}

if (DEVOPS_ORG) {
  // With a PAT the DevOps server needs no az login: @azure-devops/mcp reads
  // base64("<user>:<pat>") from PERSONAL_ACCESS_TOKEN (the user part is
  // ignored) and only sends it over https to dev.azure.com hosts.
  const devopsArgs = DEVOPS_PAT
    ? [DEVOPS_ORG, '--authentication', 'pat']
    : [DEVOPS_ORG, '--authentication', 'azcli'];
  if (TENANT && !DEVOPS_PAT) devopsArgs.push('--tenant', TENANT);
  const devopsEnv = { ...process.env };
  if (DEVOPS_PAT) {
    devopsEnv.PERSONAL_ACCESS_TOKEN = Buffer.from(`mcp-azure:${DEVOPS_PAT}`).toString('base64');
  }
  const actingAs = DEVOPS_PAT
    ? 'acting as the owner of the configured personal access token (limited to its scopes)'
    : 'acting as the user signed in with az login';
  console.log(`[devops] Authentication: ${DEVOPS_PAT ? 'personal access token' : 'az login'}`);

  upstreams.push(new Upstream({
    id: 'devops',
    label: 'Azure DevOps MCP Server',
    serverName: 'mcp-azure-devops',
    command: `${BIN_DIR}/mcp-server-azuredevops`,
    args: devopsArgs,
    env: devopsEnv,
    needsAzLogin: !DEVOPS_PAT,
    argLimits: { search_code: { top: SEARCH_CODE_MAX_TOP } },
    // @azure-devops/mcp has no read-only switch, but annotates every tool
    // (the server refuses to register a tool without annotations).
    filterTool: READ_ONLY ? tool => tool.annotations?.readOnlyHint === true : null,
    instructions: [
      `Provides Azure DevOps tools for organization '${DEVOPS_ORG}' (https://dev.azure.com/${DEVOPS_ORG}), ${actingAs}.`,
      DEVOPS_PROJECTS.length > 0
        ? `The user mainly works in the projects ${DEVOPS_PROJECTS.map(p => `'${p}'`).join(', ')}; use these when a tool needs a project and the user did not name one.`
        : '',
      'Use them for work items, boards, repositories, pull requests, pipelines/builds, wikis and code search.',
      readOnlyNote,
      'Prefer these tools over any general-purpose shell or code-execution tool for Azure DevOps questions.',
    ].filter(Boolean).join(' '),
  }));
} else {
  console.log('[devops] devops_organization is empty; Azure DevOps MCP server disabled.');
}

function createProxyServer(up) {
  const server = new Server(
    { name: up.serverName, version: VERSION },
    {
      capabilities: { tools: { listChanged: true } },
      instructions: up.instructions,
    },
  );

  server.setRequestHandler(ListToolsRequestSchema, async () => ({ tools: up.tools }));

  server.setRequestHandler(CallToolRequestSchema, async (req, extra) => {
    const client = up.client;
    if (!client) {
      return errorResult(`${up.label} is not available right now (starting or restarting${up.needsAzLogin ? ', or Azure login pending' : ''}). Check the app log.`);
    }
    const name = req.params.name;
    if (!up.tools.some(t => t.name === name)) {
      return errorResult(`Tool '${name}' is not available${READ_ONLY && up.filterTool ? ' (the app is running in read-only mode)' : ''}.`);
    }

    // Cap arguments that make a single call too heavy (see SEARCH_CODE_MAX_TOP).
    let args = req.params.arguments;
    const capped = [];
    for (const [key, max] of Object.entries(up.argLimits?.[name] ?? {})) {
      const value = Number(args?.[key]);
      if (Number.isFinite(value) && value > max) {
        args = { ...args, [key]: max };
        capped.push(`${key} ${value} -> ${max}`);
      }
    }
    if (capped.length > 0) {
      console.log(`[${up.id}] ${name}: capped ${capped.join(', ')}`);
    }

    const result = await client.callTool(
      { name, arguments: args },
      undefined,
      { timeout: TOOL_CALL_TIMEOUT_MS, signal: extra?.signal },
    );

    const notes = [];
    const truncated = truncateResult(result);
    if (truncated) {
      console.log(`[${up.id}] ${name}: result truncated ${formatCount(truncated.total)} -> ${formatCount(truncated.kept)} chars`);
      notes.push(`Note: the app truncated this result to the first ${formatCount(truncated.kept)} of ${formatCount(truncated.total)} characters. Narrow the query (project, repository, path, date range) or request fewer results.`);
    }
    if (capped.length > 0) {
      notes.push(`Note: the app capped ${capped.join(', ')} for ${name} to limit memory use. Use skip to page through more results.`);
    }
    if (notes.length > 0 && Array.isArray(result?.content)) {
      result.content = [...result.content, ...notes.map(text => ({ type: 'text', text }))];
    }
    return result;
  });

  return server;
}

const API_KEY_DIGEST = createHash('sha256').update(API_KEY).digest();

function requireApiKey(req, res, next) {
  const match = /^Bearer\s+(.+)$/i.exec(req.headers.authorization ?? '');
  const presented = match ? match[1].trim() : '';
  const digest = createHash('sha256').update(presented).digest();
  if (!presented || !timingSafeEqual(digest, API_KEY_DIGEST)) {
    res.status(401).set('WWW-Authenticate', 'Bearer').json({
      jsonrpc: '2.0',
      error: { code: -32001, message: 'Unauthorized: missing or invalid bearer token' },
      id: null,
    });
    return;
  }
  next();
}

function getSessionId(req) {
  const sessionId = req.headers['mcp-session-id'];
  return Array.isArray(sessionId) ? sessionId[0] : sessionId;
}

function sendJsonRpcError(res, status, code, message) {
  res.status(status).json({
    jsonrpc: '2.0',
    error: { code, message },
    id: null,
  });
}

async function createSession(up, req, res) {
  const server = createProxyServer(up);
  const transport = new StreamableHTTPServerTransport({
    sessionIdGenerator: () => randomUUID(),
    onsessioninitialized: sessionId => {
      up.sessions.set(sessionId, { transport, server });
    },
  });

  let closing = false;
  transport.onclose = async () => {
    if (closing) return;
    closing = true;
    const sessionId = transport.sessionId;
    if (sessionId) {
      up.sessions.delete(sessionId);
    }
    try {
      await server.close();
    } catch (e) {
      // ignore
    }
  };

  await server.connect(transport);
  await transport.handleRequest(req, res, req.body);
}

async function handlePost(up, req, res) {
  const sessionId = getSessionId(req);
  const session = sessionId ? up.sessions.get(sessionId) : undefined;

  if (session) {
    await session.transport.handleRequest(req, res, req.body);
    return;
  }

  if (sessionId) {
    sendJsonRpcError(res, 404, -32000, 'Session not found');
    return;
  }

  if (!isInitializeRequest(req.body)) {
    sendJsonRpcError(res, 400, -32000, 'Bad Request: No valid session ID provided');
    return;
  }

  await createSession(up, req, res);
}

async function handleSessionRequest(up, req, res) {
  const sessionId = getSessionId(req);
  const session = sessionId ? up.sessions.get(sessionId) : undefined;

  if (!session) {
    sendJsonRpcError(res, sessionId ? 404 : 400, -32000, 'Invalid or missing session ID');
    return;
  }

  await session.transport.handleRequest(req, res);
}

function guarded(handler) {
  return async (req, res) => {
    try {
      await handler(req, res);
    } catch (error) {
      console.error('Error handling MCP request:', error);
      if (!res.headersSent) {
        sendJsonRpcError(res, 500, -32603, 'Internal server error');
      }
    }
  };
}

const app = express();

for (const up of upstreams) {
  const path = `/${up.id}/mcp`;
  app.post(path, requireApiKey, express.json({ limit: '4mb' }), guarded((req, res) => handlePost(up, req, res)));
  app.get(path, requireApiKey, guarded((req, res) => handleSessionRequest(up, req, res)));
  app.delete(path, requireApiKey, guarded((req, res) => handleSessionRequest(up, req, res)));
}

app.listen(PORT, '0.0.0.0', () => {
  console.log(`MCP Azure Streamable HTTP server listening on port ${PORT}`);
  for (const up of upstreams) {
    console.log(`Endpoint: /${up.id}/mcp (${up.label})`);
  }
  console.log(`Read-only mode: ${READ_ONLY ? 'on' : 'OFF'}`);
  console.log(`Max tool result size: ${formatCount(MAX_RESULT_CHARS)} characters`);
});

for (const up of upstreams) {
  up.run();
}

process.on('unhandledRejection', error => {
  console.error('Unhandled rejection:', error);
});

function shutdown(signal) {
  console.log(`Received ${signal}, shutting down`);
  for (const up of upstreams) up.stop();
  process.exit(0);
}
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
