// Docker HEALTHCHECK (Supervisor reads it for the app's state). Healthy when
// the MCP endpoint refuses a request without a key with 401: that proves the
// server is up without doing any work.
import { readFileSync } from 'fs';

let port = 3003;
try {
  port = JSON.parse(readFileSync('/data/options.json', 'utf8')).port ?? port;
} catch {
  process.exit(1);
}
const response = await fetch(`http://127.0.0.1:${port}/mcp`, {
  method: 'POST',
  signal: AbortSignal.timeout(5000),
}).catch(() => null);
process.exit(response?.status === 401 ? 0 : 1);
