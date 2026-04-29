# Quickstart — Copilot CLI Sandbox

**Time: ~10 minutes** (assumes `az`, `gh`, `openssl`, and Copilot CLI are installed)

---

## 1. Clone & Configure (2 min)

```bash
cd copilot-cli-sandbox
cp env.template .env
```

## 2. Create Azure Service Principal (2 min)

```bash
az login
az ad sp create-for-rbac \
  --name "copilot-sandbox-sp" \
  --role contributor \
  --scopes /subscriptions/YOUR_SUB_ID/resourceGroups/YOUR_RG

# Copy appId → AZURE_CLIENT_ID in .env
# Copy password → AZURE_CLIENT_SECRET in .env
# Copy tenant → AZURE_TENANT_ID in .env
```

## 3. Create GitHub App (4 min)

1. Go to: https://github.com/settings/apps/new
2. Set permissions: Contents(R), Issues(RW), PRs(RW), Metadata(R)
3. Create → note **App ID** → add to `.env` as `GITHUB_APP_ID`
4. Generate private key → save as `private-key.pem` in this directory
5. Install on your target repos → note **Installation ID** → add to `.env`

## 4. Generate Token & Launch (2 min)

```bash
# Make scripts executable
chmod +x *.sh

# Generate GitHub App installation token
./generate-gh-app-token.sh
# → Say "y" to write token to .env

# Launch (logs in + starts Copilot)
./setup.sh
```

## 5. You're Running! 🎉

Copilot CLI is now using your sandboxed identity. Verify with:

```bash
# In another terminal:
./verify-identity.sh
```

---

## Daily Use

```bash
# Switch to sandbox mode
source switch-identity.sh agent

# Refresh token (every ~1 hour)
./generate-gh-app-token.sh

# Launch with dashboard
node dashboard/server.js &
./copilot-wrapper.sh

# Switch back to personal
source switch-identity.sh user
```

---

## What You Get

| Feature | How |
|---------|-----|
| Narrow GitHub access | GitHub App installed on specific repos only |
| Narrow Azure access | SP scoped to specific resource groups |
| Identity switching | `source switch-identity.sh [user|agent]` |
| Visual confirmation | `./verify-identity.sh` or dashboard |
| Session logging | `./copilot-wrapper.sh` logs to `dashboard/session.log` |
