#!/usr/bin/env bash
# =============================================================================
# copilot-theme.sh — Terminal color theme for Copilot CLI output
# =============================================================================
# Defines color functions for styled terminal output.
# Source this in scripts that want colorized output.
# =============================================================================

# Colors (ANSI escape codes)
export C_REASON="\033[0;90m"    # Gray — reasoning/thinking
export C_FINAL="\033[0;32m"     # Green — final answers
export C_CMD="\033[0;36m"       # Cyan — commands
export C_ID="\033[0;33m"        # Yellow — identity info
export C_WARN="\033[0;31m"      # Red — warnings
export C_RESET="\033[0m"        # Reset

# Helper functions
reason() { echo -e "${C_REASON}🧠 $1${C_RESET}"; }
final()  { echo -e "${C_FINAL}✅ $1${C_RESET}"; }
cmd()    { echo -e "${C_CMD}⚙️  $1${C_RESET}"; }
id()     { echo -e "${C_ID}🔐 $1${C_RESET}"; }
warn()   { echo -e "${C_WARN}⚠️  $1${C_RESET}"; }
