#!/usr/bin/env bash
# =============================================================================
# setup.sh — Full sandbox setup: Azure SP login + GitHub auth + Copilot launch
# =============================================================================
# Logs in with Service Principal, authenticates gh CLI, then launches Copilot.
# Prerequisites: az CLI, gh CLI, copilot CLI extension, .env configured
# Usage: ./setup.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Load environment
if [[ ! -f .env ]]; then
  echo "❌ Error: .env not found. Run: cp env.template .env"
  exit 1
fi

# Check .env file permissions on Unix-like systems
if [[ -f .env ]]; then
  if command -v stat &>/dev/null; then
    # Try GNU stat first, then BSD stat
    PERMS=$(stat -c %a .env 2>/dev/null || stat -f %Lp .env 2>/dev/null || echo "")
    if [[ -n "$PERMS" && "$PERMS" != "600" ]]; then
      echo "⚠️  Warning: .env is not restricted to owner-only (current: $PERMS)"
      echo "   Recommended: chmod 600 .env"
      echo ""
    fi
  fi
fi

source .env

# Validate required credentials
ERRORS=0
[[ -z "${AZURE_CLIENT_ID:-}" ]] && echo "❌ AZURE_CLIENT_ID not set" && ((ERRORS++))
[[ -z "${AZURE_CLIENT_SECRET:-}" ]] && echo "❌ AZURE_CLIENT_SECRET not set" && ((ERRORS++))
[[ -z "${AZURE_TENANT_ID:-}" ]] && echo "❌ AZURE_TENANT_ID not set" && ((ERRORS++))
[[ -z "${GITHUB_TOKEN:-}" ]] && echo "❌ GITHUB_TOKEN not set" && ((ERRORS++))

if [[ $ERRORS -gt 0 ]]; then
  echo ""
  echo "Fix the above errors in .env, then re-run."
  exit 1
fi

echo "╔══════════════════════════════════════════════╗"
echo "║   Copilot CLI Sandbox — Setup               ║"
echo "╚══════════════════════════════════════════════╝"
echo ""

# --- Azure Login ---
echo "=== 🔐 Azure Login (Service Principal) ==="
if ! az login --service-principal \
  --username "$AZURE_CLIENT_ID" \
  --password "$AZURE_CLIENT_SECRET" \
  --tenant "$AZURE_TENANT_ID" \
  --output none 2>&1; then
  echo "❌ Azure login failed. Check your SP credentials."
  exit 1
fi

AZURE_USER=$(az account show --query user.name -o tsv)
AZURE_SUB=$(az account show --query name -o tsv)
echo "✅ Azure: logged in as $AZURE_USER"
echo "   Subscription: $AZURE_SUB"
echo ""

# --- GitHub Auth ---
echo "=== 🐙 GitHub Auth ==="
echo "$GITHUB_TOKEN" | gh auth login --with-token 2>&1
GH_USER=$(gh auth status 2>&1 | grep -o 'Logged in to github.com as [^ ]*' | awk '{print $NF}' || echo "unknown")
echo "✅ GitHub: $GH_USER"
echo ""

# --- Set Copilot Token ---
export COPILOT_GITHUB_TOKEN="${COPILOT_GITHUB_TOKEN:-$GITHUB_TOKEN}"
export SANDBOX_MODE="agent"

# --- Launch ---
echo "=== 🚀 Launching Copilot CLI ==="
echo "   Mode: AGENT (sandboxed)"
echo "   Azure: $AZURE_USER"
echo "   GitHub: $GH_USER"
echo ""

gh copilot
