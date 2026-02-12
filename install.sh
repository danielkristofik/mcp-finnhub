#!/usr/bin/env bash
set -euo pipefail

REPO="https://github.com/danielkristofik/mcp-finnhub.git"
INSTALL_DIR="${MCP_FINNHUB_DIR:-$HOME/.mcp-finnhub}"

info()    { printf '\033[1;34m%s\033[0m\n' "$1"; }
success() { printf '\033[1;32m%s\033[0m\n' "$1"; }
warn()    { printf '\033[1;33m%s\033[0m\n' "$1"; }
err()     { printf '\033[1;31m%s\033[0m\n' "$1" >&2; exit 1; }

# ── Prerequisites ──────────────────────────────────────────────
command -v node >/dev/null 2>&1 || err "Node.js is required (>= 18). Install from https://nodejs.org"
NODE_MAJOR=$(node -e 'console.log(process.versions.node.split(".")[0])')
[ "$NODE_MAJOR" -ge 18 ] || err "Node.js >= 18 required, found v$(node -v)"
command -v npm  >/dev/null 2>&1 || err "npm is required"
command -v git  >/dev/null 2>&1 || err "git is required"

# ── Clone or update ───────────────────────────────────────────
if [ -d "$INSTALL_DIR" ]; then
  info "Updating existing installation in $INSTALL_DIR..."
  git -C "$INSTALL_DIR" pull --ff-only
else
  info "Cloning to $INSTALL_DIR..."
  git clone "$REPO" "$INSTALL_DIR"
fi

# ── Install & build ───────────────────────────────────────────
info "Installing dependencies..."
npm --prefix "$INSTALL_DIR" install --production=false

info "Building..."
npm --prefix "$INSTALL_DIR" run build

ENTRY_POINT="$INSTALL_DIR/build/index.js"

# ── API key ────────────────────────────────────────────────────
# Accept key via env var, CLI argument, or interactive prompt.
# read from /dev/tty so it works even when piped via curl | bash.
API_KEY="${FINNHUB_API_KEY:-${1:-}}"

if [ -z "$API_KEY" ]; then
  echo ""
  info "Finnhub API key setup"
  echo "Get your free API key at: https://finnhub.io/register"
  echo ""
  if [ -t 0 ]; then
    read -rp "Enter your Finnhub API key (or press Enter to skip): " API_KEY
  elif [ -e /dev/tty ]; then
    read -rp "Enter your Finnhub API key (or press Enter to skip): " API_KEY < /dev/tty
  else
    warn "Non-interactive shell – skipping API key prompt."
    warn "Re-run with: FINNHUB_API_KEY=your_key bash install.sh"
  fi
fi

# ── Configure Claude Code (.mcp.json) ─────────────────────────
# Claude Code reads MCP servers from .mcp.json in the project root.
# We write it into the install dir so it works when opened in Claude Code.
MCP_JSON="$INSTALL_DIR/.mcp.json"

if [ -n "$API_KEY" ]; then
  echo ""
  info "Configuring MCP server..."

  cat > "$MCP_JSON" <<CONF
{
  "mcpServers": {
    "finnhub": {
      "command": "node",
      "args": ["$ENTRY_POINT"],
      "env": {
        "FINNHUB_API_KEY": "$API_KEY"
      }
    }
  }
}
CONF
  success "Created $MCP_JSON"

  # Also configure globally in ~/.claude/settings.json so it works
  # from ANY project directory, not just mcp-finnhub.
  CLAUDE_SETTINGS="$HOME/.claude/settings.json"
  if [ -f "$CLAUDE_SETTINGS" ] && command -v jq >/dev/null 2>&1; then
    TEMP=$(mktemp)
    jq --arg entry "$ENTRY_POINT" --arg key "$API_KEY" '
      .mcpServers.finnhub = {
        "command": "node",
        "args": [$entry],
        "env": { "FINNHUB_API_KEY": $key }
      }
    ' "$CLAUDE_SETTINGS" > "$TEMP" && mv "$TEMP" "$CLAUDE_SETTINGS"
    success "Updated $CLAUDE_SETTINGS with finnhub server."
  elif [ -f "$CLAUDE_SETTINGS" ]; then
    warn "jq not found – cannot update global settings. Add finnhub MCP server manually."
  fi
fi

# ── Done ───────────────────────────────────────────────────────
echo ""
success "Installation complete!"
echo ""
echo "Entry point: $ENTRY_POINT"
echo ""

if [ -z "$API_KEY" ]; then
  echo "To configure manually, create .mcp.json in your project root:"
  echo ""
  cat <<EOF
{
  "mcpServers": {
    "finnhub": {
      "command": "node",
      "args": ["$ENTRY_POINT"],
      "env": {
        "FINNHUB_API_KEY": "YOUR_API_KEY"
      }
    }
  }
}
EOF
  echo ""
  echo "Or add the same block to ~/.claude/settings.json for global access."
  echo ""
  echo "Get your API key at: https://finnhub.io/register"
fi

echo ""
echo "Available tools:"
echo "  - get_earnings_calendar   Earnings dates & EPS estimates"
echo "  - get_economic_calendar   CPI, PPI, FOMC, NFP, GDP..."
echo "  - get_company_news        Company news & corporate events"
echo "  - get_quote               Real-time stock quote"
echo ""
