# Devil's Advocate Review: Copilot CLI Sandbox

**Reviewed:** April 29, 2026  
**Reviewer:** Security Analysis (Adversarial Mode)

---

## Verdict: **FALSE SENSE OF SECURITY**

This repository provides **minimal isolation** at best and **dangerous credential exposure** at worst. While it attempts to separate personal and service identities, the implementation has critical flaws that could lead to credential leaks, privilege confusion, and production incidents. The term "sandbox" is misleading—this is merely environment variable switching with no actual OS-level isolation.

**Use at your own risk.** Do not rely on this for production security boundaries.

---

## Critical Attack Vectors

### 1. **Token Printed to Terminal Stdout**
- **Risk:** 🔴 **CRITICAL**
- **Location:** `generate-gh-app-token.sh:105`
- **Scenario:**
  ```bash
  # Anyone watching can capture this
  echo "Token: $TOKEN"
  ```
  - Screen recordings capture the token
  - Terminal multiplexer logs (tmux, screen) record it
  - Shell session logs (`script` command) capture it
  - Over-the-shoulder viewing exposes it
  - CI/CD logs would contain it if run in automation
  - Terminal history buffers preserve it
- **Fix:**
  - **NEVER** print tokens to stdout
  - Pipe directly to files or stdin: `echo "$TOKEN" | gh auth login --with-token 2>/dev/null`
  - Use `--silent` or redirect to `/dev/null`
  - Add `set +x` to prevent xtrace from exposing it

### 2. **Process Environment Visible System-Wide**
- **Risk:** 🔴 **CRITICAL**
- **Scenario:**
  ```bash
  # Any user on the system can see your secrets
  ps eww -p $(pgrep -f copilot)
  # Shows: AZURE_CLIENT_SECRET=xxx GITHUB_TOKEN=ghp_xxx
  
  # Or via /proc (Linux)
  cat /proc/$(pgrep copilot)/environ | tr '\0' '\n' | grep SECRET
  ```
  - Every child process of the shell inherits `AZURE_CLIENT_SECRET`, `GITHUB_TOKEN`, etc.
  - Copilot CLI spawns MCP servers, language servers, subshells—all inherit these vars
  - Any malicious or buggy tool in the chain can exfiltrate them
  - Multi-user systems expose credentials to `ps aux` viewers
- **Fix:**
  - Use credential helpers instead of env vars (Azure Managed Identity, gh auth token file)
  - Clear sensitive vars immediately after use
  - Run in isolated containers/VMs if actual sandboxing is required
  - Document this risk prominently in README

### 3. **Credential Leaks via Shell History**
- **Risk:** 🟠 **HIGH**
- **Scenario:**
  ```bash
  # User accidentally types this while debugging
  echo $AZURE_CLIENT_SECRET
  # Now it's in ~/.bash_history forever (until rotation)
  
  # Or exports it for debugging
  export DEBUG=1; echo "Secret: $AZURE_CLIENT_SECRET"
  ```
  - `HISTFILE` preserves commands with expanded variables
  - Shared history across tmux panes/windows leaks context
  - Cloud shell history sync uploads it to the cloud
- **Fix:**
  - Use `set +o history` before sourcing agent-shell.sh
  - Document: "Never echo or print these variables"
  - Add `HISTIGNORE='*SECRET*:*TOKEN*'` to shell config
  - Rotate credentials after any suspected leak

### 4. **Dashboard Exposed to Network**
- **Risk:** 🟠 **HIGH**
- **Location:** `dashboard/server.js:97`
- **Scenario:**
  ```javascript
  server.listen(PORT, () => { /* defaults to 0.0.0.0 */ });
  // Anyone on your network can access http://<your-ip>:3000
  ```
  - Default Node.js `http.createServer().listen()` binds to all interfaces (0.0.0.0)
  - Session log contains usernames, timestamps, commands
  - Environment status endpoint leaks configuration details
  - No authentication/authorization
  - Corporate networks, coffee shop WiFi, VPNs all expose this
- **Fix:**
  ```javascript
  server.listen(PORT, 'localhost', () => { /* localhost only */ });
  ```
  - Add `--host=localhost` flag or `DASHBOARD_HOST=localhost` env var
  - Document network exposure risk
  - Consider adding basic auth or JWT validation

### 5. **Identity Confusion & Destructive Operations**
- **Risk:** 🟠 **HIGH**
- **Scenario:**
  ```bash
  # Terminal 1 (30 minutes ago): source profiles/agent-shell.sh
  # Terminal 2 (now): user thinks they're in personal mode
  az group delete --name PRODUCTION-RG --yes --no-wait
  # Oops—still using SP credentials with contributor access
  ```
  - Forgetting which mode you're in leads to privilege misuse
  - Multiple terminals with different profiles cause confusion
  - No persistent visual indicator (PS1 prompt not modified)
  - Token expiration silently switches behavior
  - User assumes sandbox = safe to experiment, but it's not actually isolated
- **Fix:**
  - Modify `PS1` prompt to show `[AGENT]` or `[USER]` in red/green
  - Add visual banner to every shell output
  - Require explicit confirmation before destructive operations in agent mode
  - Log all `az` and `gh` commands with identity tagging

### 6. **Token Expiration Silent Failure**
- **Risk:** 🟡 **MEDIUM**
- **Scenario:**
  ```bash
  # Hour 0:00 — token generated
  ./generate-gh-app-token.sh  # Expires at 1:00
  
  # Hour 0:59 — working fine
  gh issue create --title "Feature request"
  
  # Hour 1:01 — silent auth failure
  gh pr create  # Error: authentication required
  # User doesn't know token expired, wastes time debugging
  ```
  - GitHub App installation tokens last 1 hour
  - No automatic refresh mechanism
  - Copilot CLI fails with cryptic errors
  - User might switch to personal credentials out of frustration, defeating the sandbox
- **Fix:**
  - Add token expiration check in `verify-identity.sh`
  - Auto-refresh token if within 5 minutes of expiry
  - Show expiration time in dashboard and verify script
  - Trap auth failures and display helpful message: "Token expired—run generate-gh-app-token.sh"

### 7. **Incomplete Credential Cleanup (CLI Caching)**
- **Risk:** 🟡 **MEDIUM**
- **Location:** `profiles/user-shell.sh:9-16`
- **Scenario:**
  ```bash
  # Agent mode: login with SP
  az login --service-principal --username $AZURE_CLIENT_ID ...
  # This writes to ~/.azure/accessTokens.json
  
  # Switch to user mode
  source profiles/user-shell.sh
  # Unsets env vars, but az CLI still uses cached SP token!
  
  az account show
  # Output: Still shows Service Principal, not personal account
  ```
  - `user-shell.sh` only unsets environment variables
  - Azure CLI caches tokens in `~/.azure/` regardless of env vars
  - GitHub CLI writes to `~/.config/gh/hosts.yml`
  - Unsetting vars does NOT log out of these CLIs
  - False sense of security: user thinks they switched, but they didn't
- **Fix:**
  ```bash
  # In user-shell.sh, actually log out:
  az logout 2>/dev/null || true
  gh auth logout 2>/dev/null || true
  # Then user must re-auth with personal credentials
  ```
  - Document that switching requires re-authentication
  - Warn that cached credentials persist until explicit logout

### 8. **sed Portability Issues (Minor but Real)**
- **Risk:** 🟢 **LOW**
- **Location:** `generate-gh-app-token.sh:112`
- **Scenario:**
  ```bash
  sed -i.bak "s|^GITHUB_TOKEN=.*|GITHUB_TOKEN=$TOKEN|" "$ENV_FILE"
  # On macOS: works
  # On BSD: works
  # On GNU sed with POSIXLY_CORRECT=1: might fail
  # On Windows Git Bash: works but leaves .bak files
  ```
  - `.bak` is portable, but the script removes it immediately (`rm -f .env.bak`)
  - If `rm` fails (permissions, NFS mount, etc.), `.bak` files accumulate and could contain old tokens
  - Not a critical issue, but sloppy
- **Fix:**
  - Use `sed -i.bak` with explicit cleanup error handling
  - Or use `perl -i.bak` for better portability
  - Or use a temp file: `sed 's/.../' .env > .env.tmp && mv .env.tmp .env`

### 9. **Race Conditions with Multiple Terminals**
- **Risk:** 🟢 **LOW**
- **Scenario:**
  ```bash
  # Terminal 1
  source profiles/agent-shell.sh
  az login --service-principal ...
  
  # Terminal 2 (simultaneously)
  source profiles/agent-shell.sh
  az login --service-principal ...
  # Both write to ~/.azure/accessTokens.json concurrently
  # JSON corruption possible
  ```
  - Concurrent logins can corrupt Azure CLI's token cache
  - gh CLI has similar issues
  - Unlikely but possible
- **Fix:**
  - Use file locking (flock) before modifying shared state
  - Document: "Don't source profiles in multiple terminals simultaneously"
  - Or accept the risk—it's rare and non-exploitable

### 10. **setup.sh Pipes Token Through stdin (Logging Risk)**
- **Risk:** 🟡 **MEDIUM**
- **Location:** `setup.sh:58`
- **Scenario:**
  ```bash
  echo "$GITHUB_TOKEN" | gh auth login --with-token 2>&1
  # If shell xtrace is on (set -x), this logs the token
  # If output is redirected, token could appear in logs
  ```
  - Piping secrets through stdout/stdin risks exposure in logs
  - `set -x` (debug mode) would echo this
  - Not critical if used carefully, but adds attack surface
- **Fix:**
  ```bash
  gh auth login --with-token <<< "$GITHUB_TOKEN" 2>/dev/null
  # Or use a temp file with restricted permissions
  ```

---

## False Claims in Documentation

### "Sandboxed identity"
- **Reality:** Environment variables are not a sandbox. Any process can read them. True sandboxing requires OS-level isolation (containers, VMs, namespaces).
- **Fix:** Rename to "Identity Switching" or "Service Principal Profile"

### "Least-privilege access"
- **Reality:** The SP has `contributor` role, which is NOT least-privilege. It can delete resources, modify IAM, etc.
- **Fix:** Document how to scope SP to `Reader` or custom roles. Provide examples.

### "Only repos the App is installed on"
- **Reality:** True for GitHub API, but Copilot CLI could still access other repos if bugs/misconfigurations exist.
- **Fix:** Clarify: "GitHub API access is scoped; Copilot CLI respects this but verify logs to confirm"

### "Hard to audit" vs "App audit log built-in"
- **Reality:** GitHub App audit logs exist, but Azure SP audit logs require Azure Monitor + Log Analytics setup, which is NOT automatic.
- **Fix:** Document how to enable Azure audit logs for SP activity

---

## Missing Warnings & Documentation Gaps

### 1. **No Warning About Process Environment Visibility**
- Missing: "All child processes inherit `AZURE_CLIENT_SECRET` and can exfiltrate it"
- Should warn: "Use `ps eww` to see your own secrets—so can any attacker with shell access"

### 2. **No Warning About Token Expiration UX**
- Missing: "Tokens expire after 1 hour. You'll get cryptic auth errors. Re-run `generate-gh-app-token.sh`"
- Should add: Automatic token refresh, or at least a clear error message

### 3. **No Warning About CLI Credential Caching**
- Missing: "Unsetting env vars does NOT log you out of `az` or `gh`—cached credentials persist"
- Should add: Explicit `az logout` and `gh auth logout` in `user-shell.sh`

### 4. **No Warning About Dashboard Network Exposure**
- Missing: "The dashboard listens on 0.0.0.0 by default, exposing your session log to the network"
- Should add: `server.listen(PORT, 'localhost')` and document how to expose intentionally if needed

### 5. **No Guidance on Credential Rotation**
- Missing: How often to rotate SP password, GitHub App private key
- Should add: "Rotate SP credentials monthly: `az ad sp credential reset`"

### 6. **No Incident Response Plan**
- Missing: What to do if credentials leak (token in screenshot, .env in git, etc.)
- Should add:
  1. Revoke SP credentials immediately: `az ad sp credential reset`
  2. Regenerate GitHub App private key
  3. Rotate all downstream secrets
  4. Audit logs for unauthorized access

### 7. **No Warning About False Sense of Security**
- Missing: "This is NOT a security boundary. Don't treat it as one."
- Should add: "Environment variable switching provides organizational separation, not security isolation"

### 8. **No .env File Permissions Check**
- Missing: Validation that `.env` has `chmod 600` (owner-only read)
- Should add: `setup.sh` should check and warn if `.env` is world-readable

---

## Additional Security Recommendations

### Must Fix (P0)
1. **Remove token printing** from `generate-gh-app-token.sh`
2. **Bind dashboard to localhost** (`server.listen(PORT, 'localhost')`)
3. **Add logout logic** to `user-shell.sh` (`az logout; gh auth logout`)
4. **Document process env visibility** prominently in README

### Should Fix (P1)
5. **Add PS1 prompt modification** to show `[AGENT]` or `[USER]` mode
6. **Implement token expiration checks** and auto-refresh
7. **Add .env file permission validation** (must be 600)
8. **Create incident response guide**

### Nice to Have (P2)
9. Use credential helpers instead of env vars (Azure Managed Identity, gh keyring)
10. Containerize the entire setup (actual sandboxing)
11. Add MCP-level permission enforcement (not just GitHub App scopes)

---

## Severity Summary

| Severity | Count | Issues |
|----------|-------|--------|
| 🔴 Critical | 2 | Token printing, process env visibility |
| 🟠 High | 3 | Shell history, dashboard exposure, identity confusion |
| 🟡 Medium | 3 | Token expiration UX, incomplete cleanup, stdin piping |
| 🟢 Low | 2 | sed portability, race conditions |

---

## Final Verdict

This repository is **useful for organizational separation** (separating personal vs. agent activity in logs and git history), but it is **NOT a security sandbox**. The documentation oversells the security benefits and undersells the risks.

**Recommendations:**
- Rename the repo to `copilot-cli-identity-switcher` (more accurate)
- Add a large warning banner in README: "This is NOT a security boundary"
- Fix critical issues (token printing, dashboard binding)
- Document all credential caching and cleanup limitations

**Bottom line:** Use this for convenience and auditability, NOT for security isolation. If you need actual sandboxing, use containers or VMs.

---

**Reviewed by:** Security Analysis (Adversarial Mode)  
**Date:** April 29, 2026  
**Status:** ⚠️ Use with caution—do not rely on for production security
