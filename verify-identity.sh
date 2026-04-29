#!/usr/bin/env bash
# =============================================================================
# verify-identity.sh — Display current Azure + GitHub identity and mode
# =============================================================================
# Shows which credentials are active in the current shell session.
# Usage: ./verify-identity.sh
# =============================================================================

echo ""
echo "╔══════════════════════════════════════════════╗"
echo "║   Identity Status                           ║"
echo "╚══════════════════════════════════════════════╝"
echo ""

# Mode
MODE="${SANDBOX_MODE:-not set}"
if [[ "$MODE" == "agent" ]]; then
  echo "🔒 Mode: AGENT (sandboxed)"
elif [[ "$MODE" == "user" ]]; then
  echo "🔓 Mode: USER (personal)"
else
  echo "❓ Mode: $MODE"
fi
echo ""

# Azure identity
echo "── Azure ──────────────────────────────────────"
if az account show &>/dev/null; then
  AZ_USER=$(az account show --query user.name -o tsv 2>/dev/null)
  AZ_TYPE=$(az account show --query user.type -o tsv 2>/dev/null)
  AZ_SUB=$(az account show --query name -o tsv 2>/dev/null)
  AZ_SUB_ID=$(az account show --query id -o tsv 2>/dev/null)
  echo "  User:         $AZ_USER"
  echo "  Type:         $AZ_TYPE"
  echo "  Subscription: $AZ_SUB"
  echo "  Sub ID:       ${AZ_SUB_ID:0:8}..."
else
  echo "  ❌ Not logged in (run 'az login' or './setup.sh')"
fi
echo ""

# GitHub identity
echo "── GitHub ─────────────────────────────────────"
if gh auth status &>/dev/null; then
  GH_STATUS=$(gh auth status 2>&1)
  GH_USER=$(echo "$GH_STATUS" | grep -o 'Logged in to github.com as [^ ]*' | awk '{print $NF}')
  GH_SCOPES=$(echo "$GH_STATUS" | grep -o 'Token scopes:.*' | head -1)
  echo "  User:   ${GH_USER:-unknown}"
  echo "  ${GH_SCOPES:-Scopes: unknown}"
else
  echo "  ❌ Not authenticated (run 'gh auth login' or './setup.sh')"
fi
echo ""

# Environment vars
echo "── Environment ────────────────────────────────"
if [[ -n "${AZURE_CLIENT_ID:-}" ]]; then
  echo "  AZURE_CLIENT_ID:       ${AZURE_CLIENT_ID:0:8}..."
else
  echo "  AZURE_CLIENT_ID:       <not set>"
fi
echo "  GITHUB_TOKEN:          ${GITHUB_TOKEN:+<set>}${GITHUB_TOKEN:-<not set>}"
echo "  COPILOT_GITHUB_TOKEN:  ${COPILOT_GITHUB_TOKEN:+<set>}${COPILOT_GITHUB_TOKEN:-<not set>}"
echo ""
