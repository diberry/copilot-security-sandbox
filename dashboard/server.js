// =============================================================================
// dashboard/server.js — Real-time Copilot session dashboard
// =============================================================================
// Serves a simple web UI showing identity mode, session logs, and status.
// Usage: node dashboard/server.js
// =============================================================================

const http = require('http');
const fs = require('fs');
const path = require('path');

const PORT = process.env.DASHBOARD_PORT || 3000;
const LOG_FILE = path.join(__dirname, 'session.log');
const ENV_FILE = path.join(__dirname, '..', '.env');

function getMode() {
  return process.env.SANDBOX_MODE || 'unknown';
}

function getLogContent() {
  if (!fs.existsSync(LOG_FILE)) return 'No session data yet. Start Copilot with ./copilot-wrapper.sh';
  const content = fs.readFileSync(LOG_FILE, 'utf8');
  return content
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function getEnvStatus() {
  const vars = ['AZURE_CLIENT_ID', 'AZURE_TENANT_ID', 'GITHUB_TOKEN', 'COPILOT_GITHUB_TOKEN'];
  return vars.map(v => {
    const val = process.env[v];
    return `${v}: ${val ? '✅ set' : '❌ not set'}`;
  }).join('\n');
}

const server = http.createServer((req, res) => {
  if (req.url === '/api/status') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({
      mode: getMode(),
      log: getLogContent(),
      env: getEnvStatus(),
      timestamp: new Date().toISOString()
    }));
    return;
  }

  const mode = getMode();
  const modeColor = mode === 'agent' ? '#f90' : '#0f0';
  const modeIcon = mode === 'agent' ? '🔒' : '🔓';
  const logContent = getLogContent();
  const envStatus = getEnvStatus();

  res.writeHead(200, { 'Content-Type': 'text/html' });
  res.end(`<!DOCTYPE html>
<html>
<head>
  <title>Copilot Sandbox Dashboard</title>
  <meta http-equiv="refresh" content="5">
  <style>
    body { font-family: 'JetBrains Mono', 'Cascadia Code', monospace; background: #0d1117; color: #e6edf3; padding: 24px; margin: 0; }
    h1 { color: #58a6ff; margin-bottom: 4px; }
    .subtitle { color: #8b949e; margin-bottom: 24px; }
    .card { background: #161b22; border: 1px solid #30363d; border-radius: 8px; padding: 16px; margin-bottom: 16px; }
    .card h3 { margin-top: 0; color: #58a6ff; }
    .mode { font-size: 1.4em; color: ${modeColor}; font-weight: bold; }
    pre { background: #0d1117; border: 1px solid #30363d; border-radius: 4px; padding: 12px; overflow-x: auto; font-size: 0.85em; white-space: pre-wrap; max-height: 400px; overflow-y: auto; }
    .env-status { color: #8b949e; }
    .footer { color: #484f58; margin-top: 24px; font-size: 0.8em; }
  </style>
</head>
<body>
  <h1>Copilot Sandbox Dashboard</h1>
  <p class="subtitle">Auto-refreshes every 5 seconds</p>

  <div class="card">
    <h3>Identity Mode</h3>
    <p class="mode">${modeIcon} ${mode.toUpperCase()}</p>
  </div>

  <div class="card">
    <h3>Environment</h3>
    <pre class="env-status">${envStatus}</pre>
  </div>

  <div class="card">
    <h3>Session Log</h3>
    <pre>${logContent}</pre>
  </div>

  <p class="footer">Dashboard port: ${PORT} | Last refresh: ${new Date().toISOString()}</p>
</body>
</html>`);
});

// Bind to localhost only (127.0.0.1) to prevent network exposure
server.listen(PORT, '127.0.0.1', () => {
  console.log(`🖥️  Dashboard running on http://localhost:${PORT}`);
  console.log('   Auto-refreshes every 5 seconds');
  console.log('   Press Ctrl+C to stop');
});
