#!/usr/bin/env bash
# =============================================================================
# user-shell.sh — Switch to full user identity
# =============================================================================
# Sources this file to clear sandboxed credentials and restore user context.
# Usage: source profiles/user-shell.sh
# =============================================================================

# Save original PS1 before modifying (if not already saved)
export _ORIG_PS1="${_ORIG_PS1:-${PS1:-}}"

# Clear Azure Service Principal credentials
unset AZURE_CLIENT_ID
unset AZURE_CLIENT_SECRET
unset AZURE_TENANT_ID

# Clear GitHub token overrides
unset GITHUB_TOKEN
unset COPILOT_GITHUB_TOKEN

# Logout from CLI tools (clears cached credentials, not just env vars)
az logout 2>/dev/null || true
gh auth logout --hostname github.com 2>/dev/null || true

# Set mode indicator
export SANDBOX_MODE="user"

# Set visual prompt indicator
export PS1="[🔓 USER] ${_ORIG_PS1:-\u@\h:\w\$ }"

echo "🔓 Switched to USER mode — using your personal Azure & GitHub credentials"
echo "   Run 'source profiles/agent-shell.sh' to switch back to agent mode"
