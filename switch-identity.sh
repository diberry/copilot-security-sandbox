#!/usr/bin/env bash
# =============================================================================
# switch-identity.sh — Toggle between user and agent shell profiles
# =============================================================================
# Interactive switcher that sources the right profile and confirms the change.
# Usage: source switch-identity.sh [user|agent]
# =============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CURRENT_MODE="${SANDBOX_MODE:-unknown}"

show_status() {
  echo ""
  echo "┌─────────────────────────────────────┐"
  echo "│ Current Mode: $(printf '%-22s' "$CURRENT_MODE") │"
  echo "└─────────────────────────────────────┘"
}

do_switch() {
  local target="$1"
  case "$target" in
    user)
      source "$SCRIPT_DIR/profiles/user-shell.sh"
      ;;
    agent)
      source "$SCRIPT_DIR/profiles/agent-shell.sh"
      ;;
    *)
      echo "❌ Unknown mode: $target (use 'user' or 'agent')"
      return 1 2>/dev/null || exit 1
      ;;
  esac
}

# If argument provided, switch directly
if [[ -n "${1:-}" ]]; then
  do_switch "$1"
  return 0 2>/dev/null || exit 0
fi

# Interactive mode
show_status
echo ""
echo "Switch to:"
echo "  [1] 🔓 User mode   — personal credentials"
echo "  [2] 🔒 Agent mode  — sandboxed SP + App token"
echo "  [q] Cancel"
echo ""
read -rp "Choice: " CHOICE

case "$CHOICE" in
  1|user)  do_switch "user" ;;
  2|agent) do_switch "agent" ;;
  q|Q)     echo "Cancelled." ;;
  *)       echo "Invalid choice." ;;
esac
