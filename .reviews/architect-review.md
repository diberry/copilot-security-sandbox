# Architect Review — Copilot CLI Sandbox

**Reviewer:** Architect Agent  
**Date:** 2025-01-28  
**Scope:** Security sandboxing architecture for GitHub Copilot CLI

---

## Verdict: NEEDS WORK

The repository demonstrates a solid **conceptual foundation** for identity isolation, but has **critical security gaps**, missing operational features, and incomplete implementation that prevent it from being production-ready. The core idea is sound, but execution needs significant hardening.

---

## Strengths

### 1. **Clear Separation of Concerns**
- The `profiles/` directory provides clean switching between user and agent identities
- Environment variables are properly scoped (agent-shell.sh loads, user-shell.sh clears)
- `SANDBOX_MODE` env var provides explicit mode tracking

### 2. **JWT-Based GitHub App Token Generation**
- `generate-gh-app-token.sh` correctly implements RS256 JWT signing using openssl
- Proper token expiration handling (10-minute JWT, then exchanges for 1-hour installation token)
- No external dependencies beyond openssl/curl

### 3. **User Experience**
- `switch-identity.sh` provides intuitive interactive switcher
- `verify-identity.sh` gives clear status display
- `copilot-wrapper.sh` + dashboard provide real-time identity feedback
- Good documentation (README + QUICKSTART)

### 4. **File Structure**
- Logical organization: scripts in root, profiles in `profiles/`, dashboard isolated
- `.gitignore` correctly excludes secrets (`.env`, `*.pem`, `*.key`)

---

## Critical Issues (must fix)

### 1. **Token Lifecycle is Broken** ⚠️
**Location:** `generate-gh-app-token.sh`, `setup.sh`, `profiles/agent-shell.sh`

**Problem:** GitHub App installation tokens expire after 1 hour, but there's **no automatic refresh mechanism**. Once the token expires:
- Copilot CLI will fail mid-session
- User must manually re-run `generate-gh-app-token.sh` and restart Copilot
- No warning before expiration
- `setup.sh:64` sets `COPILOT_GITHUB_TOKEN` once at launch, but never refreshes

**Fix:**
1. Add a token refresh daemon:
   ```bash
   # token-refresh-daemon.sh
   while true; do
     sleep 3300  # 55 minutes (before 60-minute expiry)
     ./generate-gh-app-token.sh --silent
     export GITHUB_TOKEN="$(grep '^GITHUB_TOKEN=' .env | cut -d= -f2)"
   done
   ```
2. Or integrate with Copilot CLI's token refresh hooks (if available)
3. Add expiry warning in `verify-identity.sh` (read `expires_at` from token response)

---

### 2. **Service Principal Credentials Never Expire** ⚠️
**Location:** `setup.sh:40-47`, `profiles/agent-shell.sh`

**Problem:** Azure SP login via `az login --service-principal` uses a static password (`AZURE_CLIENT_SECRET`) with **no rotation policy**. If this secret leaks:
- Attacker has persistent access to the scoped resource group
- No automatic revocation on password change
- `setup.sh` logs in once, but never checks if credentials are still valid

**Fix:**
1. Document mandatory rotation policy (e.g., 90 days)
2. Add credential age check:
   ```bash
   # In setup.sh or new script
   CRED_AGE=$(az ad sp credential list --id "$AZURE_CLIENT_ID" \
     --query '[0].endDateTime' -o tsv)
   # Warn if expiring in <30 days
   ```
3. Recommend certificate-based auth instead of password:
   ```bash
   az ad sp create-for-rbac --create-cert
   az login --service-principal --username "$AZURE_CLIENT_ID" \
     --tenant "$AZURE_TENANT_ID" --password "$CERT_PATH"
   ```

---

### 3. **No Isolation Enforcement at Runtime** ⚠️
**Location:** `setup.sh`, `profiles/agent-shell.sh`

**Problem:** The sandbox relies **purely on environment variables** to enforce identity isolation. There's no mechanism to prevent:
- User from manually running `az login` with personal credentials in agent mode
- User from running `gh auth login` with personal PAT
- Copilot CLI from using cached credentials if env vars aren't set
- Privilege escalation by sourcing `user-shell.sh` mid-session

**Example Attack:**
```bash
source profiles/agent-shell.sh  # Enter sandbox mode
az login                        # Overwrites SP login with personal account
# Now Copilot has full personal access despite SANDBOX_MODE=agent
```

**Fix:**
1. Add runtime guards in `profiles/agent-shell.sh`:
   ```bash
   # Override az/gh to prevent manual login
   az() {
     if [[ "$1" == "login" && "$SANDBOX_MODE" == "agent" ]]; then
       echo "❌ Manual 'az login' blocked in agent mode"
       return 1
     fi
     command az "$@"
   }
   ```
2. Or use Docker/podman for true process isolation (see "Recommendations")
3. Lock down shell with `readonly AZURE_CLIENT_ID` etc., but this is bypassable

---

### 4. **MCP Config is Non-Functional** ⚠️
**Location:** `mcp.config.json`

**Problems:**
- **Invalid JSON syntax:** Uses comments (`"note": "..."`) which are not valid in JSON
- **Unknown schema:** The structure doesn't match any documented Copilot CLI MCP config format
- **No tool restrictions:** Lists tools (`["repo", "issues", "pullRequests", "azure"]`) but doesn't specify permissions
- **Not loaded anywhere:** No script references this file or passes it to Copilot CLI

**Current content:**
```json
{
  "$schema": "https://json-schema.org/draft-07/schema",
  "name": "copilot-sandbox-agent",
  "description": "Sandboxed Copilot CLI MCP configuration with narrow permissions",
  "azure": {
    "auth": "servicePrincipal",
    "note": "Uses AZURE_CLIENT_ID/SECRET/TENANT from environment"  // Invalid
  },
  ...
}
```

**Fix:**
1. Use correct Copilot CLI MCP config format (consult official schema)
2. Remove comments (use JSON-safe structure or JSONC with proper parser)
3. Example corrected structure (hypothetical):
   ```json
   {
     "$schema": "https://...",
     "mcpServers": {
       "github": {
         "command": "gh",
         "args": ["api"],
         "env": {
           "GH_TOKEN": "$GITHUB_TOKEN"
         }
       },
       "azure": {
         "command": "az",
         "args": ["rest"],
         "env": {
           "AZURE_CLIENT_ID": "$AZURE_CLIENT_ID"
         }
       }
     }
   }
   ```
4. Integrate into launch: `copilot --mcp-config=./mcp.config.json` (if supported)

---

### 5. **Secret Handling is Weak** ⚠️
**Location:** `.env`, `env.template`, `generate-gh-app-token.sh`

**Problems:**
- `.env` file is **plain text** on disk (no encryption)
- `AZURE_CLIENT_SECRET` and `GITHUB_TOKEN` are high-value secrets
- `generate-gh-app-token.sh:116` writes token to `.env` in **plain text**
- No protection if someone has filesystem access (e.g., malware, backup leak)

**Fix:**
1. Use OS keyring instead of plain text:
   ```bash
   # Store
   secret-tool store --label="Azure SP Secret" service copilot-sandbox \
     account azure-client-secret
   
   # Retrieve
   AZURE_CLIENT_SECRET=$(secret-tool lookup service copilot-sandbox \
     account azure-client-secret)
   ```
2. Or use Azure Key Vault / GitHub Secrets for stored credentials
3. Document: "Never commit `.env` or check into version control backups"

---

### 6. **No Audit Logging** ⚠️
**Location:** `dashboard/session.log`, `copilot-wrapper.sh`

**Problem:** `dashboard/session.log` only captures:
- Session start time
- Identity at launch
- Copilot CLI stdout/stderr via `tee`

It **does NOT log:**
- Identity switches mid-session
- Token refresh events
- Failed authentication attempts
- Which Azure resources were accessed
- Which GitHub repos were accessed

**Fix:**
1. Add audit events to a separate `audit.log`:
   ```bash
   # In switch-identity.sh
   echo "$(date -Iseconds) | IDENTITY_SWITCH | $OLD_MODE → $NEW_MODE" >> audit.log
   
   # In generate-gh-app-token.sh
   echo "$(date -Iseconds) | TOKEN_REFRESH | expires=$EXPIRES" >> audit.log
   ```
2. Wrap `az` and `gh` commands to log usage:
   ```bash
   az() {
     echo "$(date -Iseconds) | AZURE_CLI | $*" >> audit.log
     command az "$@"
   }
   ```

---

## Recommendations (should fix)

### 7. **Token Expiry Visibility is Poor**
**Location:** `verify-identity.sh:62`, `generate-gh-app-token.sh:100`

**Problem:** User has no way to check when the GitHub token will expire without re-running token generation

**Fix:**
- Store `expires_at` timestamp in `.env` or separate `.token-meta` file
- Display in `verify-identity.sh`:
  ```bash
  if [[ -f .token-meta ]]; then
    EXPIRES=$(jq -r .expires_at .token-meta)
    REMAINING=$(($(date -d "$EXPIRES" +%s) - $(date +%s)))
    echo "  Token expires in: ${REMAINING}s ($EXPIRES)"
  fi
  ```

---

### 8. **No Rollback Mechanism**
**Location:** `switch-identity.sh`, `profiles/user-shell.sh`

**Problem:** If user switches from agent → user mode, there's no way to revert to the **exact previous state**

**Fix:**
- Stash previous env vars before unsetting:
  ```bash
  # In user-shell.sh
  export AZURE_CLIENT_ID_STASH="$AZURE_CLIENT_ID"
  unset AZURE_CLIENT_ID
  
  # Add profiles/restore-shell.sh
  export AZURE_CLIENT_ID="$AZURE_CLIENT_ID_STASH"
  ```

---

### 9. **Dashboard Security Risk**
**Location:** `dashboard/server.js:38-46`

**Problem:** The dashboard exposes identity info via HTTP on `localhost:3000` **without authentication**. Any process on the machine can read:
- Active Azure SP client ID
- Whether GitHub token is set
- Full session logs (which may contain sensitive output)

**Fix:**
1. Add basic auth:
   ```javascript
   const auth = require('http-auth');
   const basic = auth.basic({ file: '.htpasswd' });
   server = http.createServer(basic.check((req, res) => { ... }));
   ```
2. Or bind to `127.0.0.1` only (not `0.0.0.0`) and document the risk

---

### 10. **Missing Input Validation**
**Location:** `generate-gh-app-token.sh:24-40`, `setup.sh:22-32`

**Problem:** Scripts don't validate:
- `AZURE_TENANT_ID` is a valid GUID
- `GITHUB_APP_ID` is numeric
- `GITHUB_APP_INSTALLATION_ID` is numeric
- Private key file is actually a valid PEM-encoded RSA key

**Fix:**
```bash
# In generate-gh-app-token.sh
if ! [[ "$APP_ID" =~ ^[0-9]+$ ]]; then
  echo "❌ GITHUB_APP_ID must be numeric"
  exit 1
fi

if ! openssl rsa -in "$PRIVATE_KEY_PATH" -check -noout &>/dev/null; then
  echo "❌ Private key is invalid"
  exit 1
fi
```

---

### 11. **No Windows Support**
**Location:** All `*.sh` scripts

**Problem:** Entire repo is Bash-only. Windows users must:
- Use Git Bash / WSL / Cygwin
- Can't run natively in PowerShell

**Fix:**
1. Add PowerShell equivalents:
   - `setup.ps1`
   - `generate-gh-app-token.ps1` (harder — requires .NET crypto for RS256)
   - `switch-identity.ps1`
2. Or document "WSL required on Windows"

---

### 12. **Setup Script is Destructive**
**Location:** `setup.sh:74`

**Problem:** `exec copilot` **replaces the current shell process**, so:
- User can't return to normal shell without closing terminal
- No way to run post-setup cleanup
- Confusing UX (terminal just exits when Copilot closes)

**Fix:**
- Remove `exec`, just run `copilot` normally
- Or document: "After Copilot exits, you'll need to restart your shell"

---

## Nice to Have

### 13. **Resource Scope Validation**
Add a preflight check to verify the SP actually has access to the claimed resource group:
```bash
# In setup.sh after login
if ! az group show --name "$EXPECTED_RG" &>/dev/null; then
  echo "⚠️  Warning: SP may not have access to resource group $EXPECTED_RG"
fi
```

---

### 14. **GitHub App Permission Audit**
Script to verify the GitHub App has exactly the permissions needed:
```bash
# verify-gh-app-perms.sh
curl -H "Authorization: Bearer $JWT" \
  https://api.github.com/app/installations/$INSTALLATION_ID \
  | jq '.permissions'
```

---

### 15. **Session Recording for Compliance**
For regulated environments, add full session recording:
```bash
# In copilot-wrapper.sh
script -f -q --timing=timing.log session.typescript
# Replay later: scriptreplay -t timing.log session.typescript
```

---

### 16. **True Containerized Isolation**
For maximum security, run Copilot in a container:
```dockerfile
# Dockerfile
FROM ubuntu:22.04
RUN apt-get update && apt-get install -y gh azure-cli
ENV AZURE_CLIENT_ID=...
ENV GITHUB_TOKEN=...
USER copilot-agent
CMD ["copilot"]
```
Then: `docker run --rm -it copilot-sandbox`

---

### 17. **Pre-commit Hook**
Prevent accidental secret commits:
```bash
# .git/hooks/pre-commit
if git diff --cached --name-only | grep -q "^\.env$"; then
  echo "❌ Blocked: Attempting to commit .env"
  exit 1
fi
```

---

### 18. **Token Refresh UI Feedback**
When token refreshes in background, show notification:
```bash
# In token-refresh-daemon.sh
notify-send "Copilot Sandbox" "GitHub token refreshed (expires in 60min)"
```

---

## Security Model Soundness Assessment

### Identity Isolation: ❌ **Incomplete**
- **Environment-based isolation** is weak — trivially bypassable by running `az login` manually
- No OS-level enforcement (uid separation, cgroups, namespaces)
- Shell function overrides can be unset with `unset -f az`

### Privilege Escalation: ⚠️ **Possible**
- User can source `user-shell.sh` at any time to regain full access
- No prevention of manual credential override
- Dashboard leaks identity state to other local processes

### Audit Trail: ❌ **Insufficient**
- Only logs Copilot stdout, not identity events or CLI tool usage
- No tamper detection on logs
- Can't reconstruct what resources were accessed

### Secrets Management: ❌ **Plain Text**
- All secrets in `.env` are unencrypted
- Private key on disk is a single point of failure
- No secret rotation automation

### Least Privilege: ✅ **Good Foundation**
- Azure SP can be scoped to single resource group with Reader role
- GitHub App scoped to specific repos with minimal permissions
- Token lifespan (1 hour) limits blast radius

---

## File Layout Review

### ✅ Good Structure
- Clear separation: `profiles/`, `dashboard/`, root scripts
- Template-based config (`env.template`)
- Helper scripts are single-purpose

### ❌ Missing Files
1. `LICENSE` — repo claims MIT but no LICENSE file
2. `CONTRIBUTING.md` — how to report issues / contribute
3. `SECURITY.md` — security policy (responsible disclosure)
4. `tests/` — no automated tests for scripts
5. `.github/workflows/` — no CI to validate scripts
6. `docs/` — architecture diagrams, threat model

### ⚠️ Questionable Choices
- `copilot-theme.sh` is used by only `copilot-wrapper.sh` — could be inlined
- `dashboard/server.js` should be in `dashboard/index.js` or `dashboard/src/server.js`
- No `package.json` for dashboard (missing deps declaration, `npm start` convenience)

---

## Token Lifecycle Deep Dive

### Current Flow
1. User runs `generate-gh-app-token.sh` → gets 1-hour token
2. Token written to `.env`
3. `setup.sh` sources `.env` → logs into `gh` with token
4. Copilot CLI launched with `COPILOT_GITHUB_TOKEN` set
5. **After 1 hour:** Token expires, Copilot fails, user must restart

### Missing Pieces
- **No expiry warning** — Copilot just starts failing
- **No refresh hook** — user must manually re-run setup
- **No persistence** — if terminal closes, token is lost (must regenerate)
- **No revocation** — can't invalidate a token early if compromised

### Recommended Flow
1. Background daemon refreshes token every 55 minutes
2. New token written to `.env` atomically
3. Signal Copilot CLI to reload credentials (if possible)
4. Log all refresh events to audit log
5. On token failure, auto-retry with exponential backoff

---

## MCP Config Correctness

**Current state:** ❌ **Completely broken**

The provided `mcp.config.json` appears to be a **hypothetical schema** rather than a real Copilot CLI config. Key issues:

1. **No `$schema` validation** — the URL points to generic JSON Schema, not Copilot-specific
2. **Invalid structure** — doesn't match known MCP server config formats
3. **Comments in JSON** — `"note": "..."` fields are invalid JSON
4. **Not consumed** — no script passes this to Copilot CLI

**What's needed:**
1. Consult official Copilot CLI docs for MCP config format
2. If MCP config isn't supported yet, document as "future feature"
3. If it exists, provide a **working example** with tool restrictions

---

## Recommendations Summary (Priority Order)

### P0 — Critical
1. **Implement token refresh mechanism** (prevent mid-session failures)
2. **Fix MCP config or remove it** (currently broken)
3. **Add runtime isolation enforcement** (Docker or shell function guards)
4. **Encrypt secrets** (use OS keyring, not plain `.env`)

### P1 — High
5. **Add audit logging** (track all identity switches and API calls)
6. **Rotate SP credentials** (document policy, automate)
7. **Validate inputs** (prevent invalid config from breaking scripts)

### P2 — Medium
8. **Token expiry visibility** (show time remaining)
9. **Dashboard authentication** (protect from local process snooping)
10. **Windows support** (PowerShell scripts or WSL docs)

### P3 — Nice to Have
11. **Containerized deployment** (Docker for true isolation)
12. **Pre-commit hooks** (prevent secret leaks)
13. **Tests** (bash unit tests, CI validation)

---

## Example Threat Scenarios

### Scenario 1: Token Expiry Mid-Demo
**Impact:** User is demoing sandboxed Copilot to stakeholders. After 55 minutes, GitHub token expires. Copilot CLI starts failing with auth errors. User must exit, re-run setup, restart demo.

**Mitigation:** Implement background token refresh.

---

### Scenario 2: Local Malware Reads `.env`
**Impact:** Malware on user's machine reads `C:\...\copilot-cli-sandbox\.env`, exfiltrates `AZURE_CLIENT_SECRET` and `GITHUB_TOKEN`. Attacker now has persistent access to Azure RG and GitHub repos.

**Mitigation:** Use OS keyring; add token revocation playbook.

---

### Scenario 3: User Overwrites Identity
**Impact:** User accidentally runs `az login` in agent mode, overwriting SP login with personal account. Copilot now has full personal access despite `SANDBOX_MODE=agent` banner.

**Mitigation:** Add shell function guards to block `az login` in agent mode.

---

### Scenario 4: Dashboard Exposed on Network
**Impact:** User accidentally binds dashboard to `0.0.0.0:3000` instead of `localhost`. Dashboard is now accessible from LAN, exposing identity info and session logs to anyone on the network.

**Mitigation:** Enforce `127.0.0.1` bind; add auth; document risk.

---

## Final Verdict Justification

**Why "NEEDS WORK" instead of "PASS":**

The repo demonstrates **good intent** and **reasonable UX**, but has:
- **Critical security gaps** (token expiry, secret storage, isolation enforcement)
- **Broken functionality** (MCP config doesn't work)
- **Missing operational features** (audit logs, credential rotation, Windows support)

With the recommended fixes, this could become a **production-grade sandbox**. As-is, it's a **proof-of-concept** that works for demos but isn't secure enough for real use.

---

## References

- Azure Service Principal best practices: https://learn.microsoft.com/azure/active-directory/develop/security-best-practices-for-app-registration
- GitHub App authentication: https://docs.github.com/apps/creating-github-apps/authenticating-with-a-github-app
- OWASP Secrets Management: https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html
