#!/usr/bin/env bash
# =============================================================================
# user-shell.sh — Switch to full user identity
# =============================================================================
# Sources this file to clear sandboxed credentials and restore user context.
# Usage: source profiles/user-shell.sh
# =============================================================================

# Clear Azure Service Principal credentials
unset AZURE_CLIENT_ID
unset AZURE_CLIENT_SECRET
unset AZURE_TENANT_ID

# Clear GitHub token overrides
unset GITHUB_TOKEN
unset COPILOT_GITHUB_TOKEN

# Set mode indicator
export SANDBOX_MODE="user"

echo "🔓 Switched to USER mode — using your personal Azure & GitHub credentials"
echo "   Run 'source profiles/agent-shell.sh' to switch back to agent mode"
