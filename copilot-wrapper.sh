#!/usr/bin/env bash
# =============================================================================
# copilot-wrapper.sh — Launch Copilot CLI with identity dashboard
# =============================================================================
# Shows current identity info, then launches Copilot CLI with session logging.
# Usage: ./copilot-wrapper.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/copilot-theme.sh"

# Ensure log directory exists
mkdir -p "$SCRIPT_DIR/dashboard"
LOG_FILE="$SCRIPT_DIR/dashboard/session.log"

# Header
echo ""
echo "╔══════════════════════════════════════════════╗"
echo "║   Copilot CLI — Sandbox Wrapper             ║"
echo "╚══════════════════════════════════════════════╝"
echo ""

# Identity display
MODE="${SANDBOX_MODE:-unknown}"
if [[ "$MODE" == "agent" ]]; then
  id "Mode: 🔒 AGENT (sandboxed)"
else
  id "Mode: 🔓 USER (personal)"
fi

echo ""
id "Azure:"
if az account show &>/dev/null; then
  AZ_USER=$(az account show --query user.name -o tsv 2>/dev/null || echo "unknown")
  AZ_TYPE=$(az account show --query user.type -o tsv 2>/dev/null || echo "unknown")
  echo "    $AZ_USER ($AZ_TYPE)"
else
  warn "Not logged in"
fi

id "GitHub:"
if gh auth status &>/dev/null; then
  GH_USER=$(gh auth status 2>&1 | grep -o 'Logged in to github.com as [^ ]*' | awk '{print $NF}' || echo "unknown")
  echo "    $GH_USER"
else
  warn "Not authenticated"
fi

echo ""
cmd "Launching Copilot CLI..."
echo "   Session log: $LOG_FILE"
echo ""

# Log session start (using portable date format for macOS compatibility)
{
  echo "=== Session Started: $(date -u +"%Y-%m-%dT%H:%M:%SZ") ==="
  echo "Mode: $MODE"
  echo "Azure: $(az account show --query user.name -o tsv 2>/dev/null || echo 'not logged in')"
  echo "GitHub: $(gh auth status 2>&1 | grep -o 'as [^ ]*' | head -1 || echo 'not authed')"
  echo "---"
} > "$LOG_FILE"

# Launch Copilot with tee for logging
gh copilot 2>&1 | tee -a "$LOG_FILE"
