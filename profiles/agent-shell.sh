#!/usr/bin/env bash
# =============================================================================
# agent-shell.sh — Switch to sandboxed agent identity
# =============================================================================
# Sources .env to load Service Principal + GitHub App token credentials.
# Usage: source profiles/agent-shell.sh
# =============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="$SCRIPT_DIR/../.env"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "❌ Error: .env file not found at $ENV_FILE"
  echo "   Copy env.template to .env and fill in your credentials."
  return 1 2>/dev/null || exit 1
fi

# shellcheck source=/dev/null
source "$ENV_FILE"

# Save original PS1 before modifying
export _ORIG_PS1="${PS1:-}"

# Validate required vars
missing=()
[[ -z "$AZURE_CLIENT_ID" ]] && missing+=("AZURE_CLIENT_ID")
[[ -z "$AZURE_CLIENT_SECRET" ]] && missing+=("AZURE_CLIENT_SECRET")
[[ -z "$AZURE_TENANT_ID" ]] && missing+=("AZURE_TENANT_ID")
[[ -z "$GITHUB_TOKEN" ]] && missing+=("GITHUB_TOKEN")

if [[ ${#missing[@]} -gt 0 ]]; then
  echo "⚠️  Warning: Missing variables: ${missing[*]}"
  echo "   Some operations may fail. Check your .env file."
fi

# Set mode indicator
export SANDBOX_MODE="agent"

# Set visual prompt indicator
export PS1="[🔒 AGENT] ${_ORIG_PS1:-\u@\h:\w\$ }"

# Set Copilot token if not explicitly overridden
if [[ -z "$COPILOT_GITHUB_TOKEN" && -n "$GITHUB_TOKEN" ]]; then
  export COPILOT_GITHUB_TOKEN="$GITHUB_TOKEN"
fi

echo "🔒 Switched to AGENT mode — using sandboxed Service Principal + GitHub App"
echo "   Azure SP: ${AZURE_CLIENT_ID:0:8}..."
echo "   GitHub:   token loaded"
echo "   Run 'source profiles/user-shell.sh' to switch back to user mode"
