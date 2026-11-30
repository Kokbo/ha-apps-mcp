"""Docker HEALTHCHECK (Supervisor reads it for the app's state).

Healthy when the MCP endpoint refuses a request without a key with 401: that
proves the server is up without doing any work.
"""

import json
import sys
import urllib.error
import urllib.request

try:
    with open("/data/options.json", encoding="utf-8") as f:
        port = json.load(f).get("port", 3004)
except (OSError, ValueError):
    sys.exit(1)

request = urllib.request.Request(f"http://127.0.0.1:{port}/mcp", data=b"", method="POST")
try:
    urllib.request.urlopen(request, timeout=5)  # noqa: S310 - fixed local URL
except urllib.error.HTTPError as error:
    sys.exit(0 if error.code == 401 else 1)
except OSError:
    sys.exit(1)
sys.exit(1)
