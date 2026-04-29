# Copilot CLI Sandbox

Run GitHub Copilot CLI under a **sandboxed identity** — a GitHub App + Azure Service Principal — instead of your personal credentials. This gives you least-privilege access scoped to specific repos and resource groups.

## ⚠️ Security Model

**This provides identity SWITCHING and organizational separation, NOT OS-level sandboxing.**

- ✅ **What it does:** Isolates credentials at the application level (Azure SP + GitHub App)
- ✅ **Benefits:** Reduces blast radius, improves auditability, enforces least privilege
- ❌ **What it doesn't do:** Provide OS-level isolation (no container/VM boundary)
- ⚠️ **Risk:** A determined attacker with shell access could bypass these controls

**For true isolation:** Use containers (Docker, Podman) or VMs instead of shell profile switching.

## Why?

| Personal credentials | Sandboxed identity |
|---|---|
| Full org access | Only repos the App is installed on |
| All Azure subscriptions | Only assigned resource groups |
| Your personal token scopes | Minimal App permissions |
| Hard to audit | App audit log built-in |

## Architecture

```
┌─────────────────────────────────────────────────┐
│  Your Terminal                                    │
│                                                  │
│  ┌──────────────┐    ┌──────────────────────┐   │
│  │ user-shell   │    │ agent-shell          │   │
│  │ (personal)   │◄──►│ (Service Principal   │   │
│  │              │    │  + GitHub App token)  │   │
│  └──────────────┘    └──────────────────────┘   │
│         │                      │                 │
│         ▼                      ▼                 │
│  ┌──────────────────────────────────────────┐   │
│  │         Copilot CLI                       │   │
│  │  (uses whatever identity is active)       │   │
│  └──────────────────────────────────────────┘   │
└─────────────────────────────────────────────────┘
```

## Prerequisites

| Tool | Install |
|------|---------|
| **Azure CLI** (`az`) | [Install](https://learn.microsoft.com/cli/azure/install-azure-cli) |
| **GitHub CLI** (`gh`) | [Install](https://cli.github.com/) |
| **Copilot CLI** | `gh extension install github/gh-copilot` |
| **openssl** | Pre-installed on macOS/Linux; on Windows use Git Bash |
| **Node.js** (optional) | For the dashboard — [Install](https://nodejs.org/) |

## Setup

### 1. Create a GitHub App

1. Go to **Settings → Developer settings → GitHub Apps → New GitHub App**
2. Configure:
   - **Name:** `copilot-sandbox-<yourname>`
   - **Homepage:** `https://github.com/<your-org>`
   - **Permissions (Repository):**
     - Contents: Read
     - Issues: Read & Write
     - Pull Requests: Read & Write
     - Metadata: Read
   - **Where can this app be installed:** Only on this account
3. After creation:
   - Note the **App ID**
   - Generate a **private key** (downloads as `.pem`)
   - Install the App on specific repositories
   - Note the **Installation ID** (from the URL after installing)

### 2. Create an Azure Service Principal

```bash
# Login with your personal account first
az login

# Create SP scoped to a specific resource group
az ad sp create-for-rbac \
  --name "copilot-sandbox-sp" \
  --role contributor \
  --scopes /subscriptions/<SUBSCRIPTION_ID>/resourceGroups/<RESOURCE_GROUP>
```

Save the output — you'll need `appId`, `password`, and `tenant`.

### 3. Configure Environment

```bash
# Copy template
cp env.template .env

# Edit .env with your values:
# - AZURE_CLIENT_ID = appId from step 2
# - AZURE_CLIENT_SECRET = password from step 2
# - AZURE_TENANT_ID = tenant from step 2
# - GITHUB_APP_ID = from step 1
# - GITHUB_APP_INSTALLATION_ID = from step 1
# - GITHUB_APP_PRIVATE_KEY_PATH = path to your .pem file
```

### 4. Generate GitHub Token

```bash
chmod +x generate-gh-app-token.sh
./generate-gh-app-token.sh
```

This generates a short-lived installation token and optionally writes it to `.env`.

### 5. Run Setup

```bash
chmod +x setup.sh
./setup.sh
```

This logs into Azure with the SP, authenticates `gh` with the App token, and launches Copilot.

## Usage

### Switch Identities

```bash
# Interactive switcher
source switch-identity.sh

# Direct switch
source switch-identity.sh agent    # Sandboxed
source switch-identity.sh user     # Personal
```

### Verify Current Identity

```bash
./verify-identity.sh
```

Shows which Azure account and GitHub user are active.

### Launch Copilot with Dashboard

```bash
# Terminal 1: Start dashboard
node dashboard/server.js

# Terminal 2: Launch Copilot
./copilot-wrapper.sh
```

Open `http://localhost:3000` to see the live dashboard.

### Quick Launch (No Dashboard)

```bash
source profiles/agent-shell.sh
./setup.sh
```

## File Structure

```
copilot-cli-sandbox/
├── .env                      # Your secrets (git-ignored)
├── .gitignore
├── env.template              # Template for .env
├── mcp.config.json           # MCP server config (example, schema may evolve)
├── README.md                 # This file
├── QUICKSTART.md             # Fast-path guide
├── setup.sh                  # Full setup + launch
├── generate-gh-app-token.sh  # JWT → installation token
├── switch-identity.sh        # Toggle user/agent mode
├── verify-identity.sh        # Show current identity
├── copilot-wrapper.sh        # Copilot with identity banner
├── copilot-theme.sh          # Terminal color helpers
├── profiles/
│   ├── user-shell.sh         # Clear sandbox vars
│   └── agent-shell.sh        # Load sandbox vars
└── dashboard/
    ├── server.js             # Web dashboard (Node.js)
    └── session.log           # Session output (git-ignored)
```

## Security Notes

⚠️ **Important considerations:**

1. **Never commit `.env` or `.pem` files** — they're in `.gitignore` but double-check before pushing.
2. **GitHub App tokens expire** — installation tokens last 1 hour. Re-run `generate-gh-app-token.sh` to refresh.
3. **Service Principal scope** — create the SP with the narrowest possible `--scopes`. Use `Reader` role if you don't need write access.
4. **Token rotation** — rotate the SP password periodically with `az ad sp credential reset`.
5. **Audit** — GitHub App activity is logged under the App's audit log, separate from your personal activity.
6. **Private key storage** — store `.pem` files outside the repo or in a secrets manager. The path in `.env` can point anywhere.
7. **MCP config** — `mcp.config.json` is an example configuration. The Copilot CLI MCP schema is still evolving; adjust as needed.
8. **File permissions** — keep `.env` restricted: `chmod 600 .env` on Unix systems.

## Troubleshooting

| Problem | Fix |
|---------|-----|
| `az login` fails | Verify `AZURE_CLIENT_ID`, `AZURE_CLIENT_SECRET`, `AZURE_TENANT_ID` in `.env` |
| `gh auth` fails | Re-run `./generate-gh-app-token.sh` — token may have expired |
| JWT generation fails | Ensure `openssl` is available and `.pem` file path is correct |
| Dashboard empty | Start Copilot with `./copilot-wrapper.sh` (not plain `copilot`) |
| Permission denied | Run `chmod +x *.sh` to make scripts executable |

## License

MIT
