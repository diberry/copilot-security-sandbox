#!/usr/bin/env bash
# =============================================================================
# generate-gh-app-token.sh — Generate GitHub App installation access token
# =============================================================================
# Uses openssl + curl (no external JWT libraries needed).
# Generates a JWT from the App's private key, then exchanges it for an
# installation access token.
#
# Prerequisites: openssl, curl, base64
# Usage: ./generate-gh-app-token.sh
# =============================================================================
set -euo pipefail

# Load config from .env
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="$SCRIPT_DIR/.env"

if [[ -f "$ENV_FILE" ]]; then
  # shellcheck source=/dev/null
  source "$ENV_FILE"
fi

# Allow override via args or env
APP_ID="${GITHUB_APP_ID:-${1:-}}"
INSTALLATION_ID="${GITHUB_APP_INSTALLATION_ID:-${2:-}}"
PRIVATE_KEY_PATH="${GITHUB_APP_PRIVATE_KEY_PATH:-${3:-./private-key.pem}}"

# Validate inputs
if [[ -z "$APP_ID" ]]; then
  echo "❌ Error: GITHUB_APP_ID not set. Set in .env or pass as arg 1."
  exit 1
fi
if [[ -z "$INSTALLATION_ID" ]]; then
  echo "❌ Error: GITHUB_APP_INSTALLATION_ID not set. Set in .env or pass as arg 2."
  exit 1
fi
if [[ ! -f "$PRIVATE_KEY_PATH" ]]; then
  echo "❌ Error: Private key not found at: $PRIVATE_KEY_PATH"
  exit 1
fi

echo "🔑 Generating GitHub App token..."
echo "   App ID:          $APP_ID"
echo "   Installation ID: $INSTALLATION_ID"
echo "   Key:             $PRIVATE_KEY_PATH"

# --- JWT Generation (RS256 via openssl) ---

# Base64url encode (no padding, URL-safe)
b64url() {
  openssl base64 -e -A | tr '+/' '-_' | tr -d '='
}

# Header
HEADER=$(printf '{"alg":"RS256","typ":"JWT"}' | b64url)

# Payload — issued 60s ago, expires in 10 minutes
NOW=$(date +%s)
IAT=$((NOW - 60))
EXP=$((NOW + 600))
PAYLOAD=$(printf '{"iss":"%s","iat":%d,"exp":%d}' "$APP_ID" "$IAT" "$EXP" | b64url)

# Signature
UNSIGNED="$HEADER.$PAYLOAD"
SIGNATURE=$(printf '%s' "$UNSIGNED" | \
  openssl dgst -sha256 -sign "$PRIVATE_KEY_PATH" -binary | b64url)

JWT="$UNSIGNED.$SIGNATURE"

echo "✅ JWT generated (expires in 10 minutes)"

# --- Exchange JWT for Installation Token ---

echo "🔄 Requesting installation access token..."

RESPONSE=$(curl -s -w "\n%{http_code}" -X POST \
  -H "Authorization: Bearer $JWT" \
  -H "Accept: application/vnd.github+json" \
  -H "X-GitHub-Api-Version: 2022-11-28" \
  "https://api.github.com/app/installations/$INSTALLATION_ID/access_tokens")

HTTP_CODE=$(echo "$RESPONSE" | tail -1)
BODY=$(echo "$RESPONSE" | sed '$d')

if [[ "$HTTP_CODE" != "201" ]]; then
  echo "❌ Error: GitHub API returned HTTP $HTTP_CODE"
  echo "$BODY" | head -5
  exit 1
fi

# Extract token
TOKEN=$(echo "$BODY" | grep -o '"token":"[^"]*"' | head -1 | cut -d'"' -f4)

if [[ -z "$TOKEN" ]]; then
  echo "❌ Error: Could not extract token from response"
  echo "$BODY" | head -5
  exit 1
fi

EXPIRES=$(echo "$BODY" | grep -o '"expires_at":"[^"]*"' | head -1 | cut -d'"' -f4)

echo "✅ Installation token generated!"
echo "   Expires: $EXPIRES"
echo ""

# Optionally update .env
read -rp "Write token to .env? [y/N] " UPDATE
if [[ "$UPDATE" =~ ^[Yy]$ ]]; then
  if grep -q "^GITHUB_TOKEN=" "$ENV_FILE" 2>/dev/null; then
    sed -i.bak "s|^GITHUB_TOKEN=.*|GITHUB_TOKEN=$TOKEN|" "$ENV_FILE"
    rm -f "$ENV_FILE.bak"
  else
    echo "GITHUB_TOKEN=$TOKEN" >> "$ENV_FILE"
  fi
  echo "✅ .env updated with new token"
else
  echo "ℹ️  Token not written. Check .env or re-run with --write flag"
fi
