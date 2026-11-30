// Docker HEALTHCHECK (Supervisor reads it for the app's state). Healthy when
// an MCP endpoint refuses a request without a key with 401: that proves the
// server is up without doing any work. While run.sh waits for the device-code
// login (no HTTP server yet) it reports healthy, so the Supervisor watchdog
// doesn't restart the app halfway through the login.
import { existsSync } from 'fs';

if (existsSync('/tmp/az-login-pending')) process.exit(0);

const probe = path => fetch(`http://127.0.0.1:3005${path}`, {
  method: 'POST',
  signal: AbortSignal.timeout(5000),
}).then(r => r.status === 401, () => false);

// Only the endpoints of enabled servers exist; one answering is enough.
const results = await Promise.all(['/azure/mcp', '/devops/mcp'].map(probe));
process.exit(results.some(Boolean) ? 0 : 1);
