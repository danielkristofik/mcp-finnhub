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

# ── Helper: write or merge MCP config into a JSON file ────────
write_mcp_config() {
  local config_file="$1"
  local config_dir
  config_dir=$(dirname "$config_file")

  mkdir -p "$config_dir"

  if [ -f "$config_file" ] && command -v jq >/dev/null 2>&1; then
    TEMP=$(mktemp)
    jq --arg entry "$ENTRY_POINT" --arg key "$API_KEY" '
      .mcpServers.finnhub = {
        "command": "node",
        "args": [$entry],
        "env": { "FINNHUB_API_KEY": $key }
      }
    ' "$config_file" > "$TEMP" && mv "$TEMP" "$config_file"
    success "Updated $config_file"
  elif [ -f "$config_file" ]; then
    warn "jq not found – cannot merge into $config_file. Add finnhub MCP server manually."
  else
    cat > "$config_file" <<CONF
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
    success "Created $config_file"
  fi
}

# ── Configure MCP server ──────────────────────────────────────
if [ -n "$API_KEY" ]; then
  echo ""
  info "Configuring MCP server..."

  # 1) Claude Desktop app (macOS / Linux)
  #    macOS: ~/Library/Application Support/Claude/claude_desktop_config.json
  #    Linux: ~/.config/Claude/claude_desktop_config.json
  if [ "$(uname)" = "Darwin" ]; then
    DESKTOP_CONFIG="$HOME/Library/Application Support/Claude/claude_desktop_config.json"
  else
    DESKTOP_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/Claude/claude_desktop_config.json"
  fi
  write_mcp_config "$DESKTOP_CONFIG"

  # 2) Claude Code CLI – project-level .mcp.json
  write_mcp_config "$INSTALL_DIR/.mcp.json"

  # 3) Claude Code CLI – global ~/.claude/settings.json
  CLAUDE_SETTINGS="$HOME/.claude/settings.json"
  if [ -f "$CLAUDE_SETTINGS" ]; then
    write_mcp_config "$CLAUDE_SETTINGS"
  fi
fi

# ── Done ───────────────────────────────────────────────────────
echo ""
success "Installation complete!"
echo ""
echo "Entry point: $ENTRY_POINT"
echo ""

if [ -z "$API_KEY" ]; then
  echo "To configure manually, add this to your Claude config:"
  echo ""
  echo "  Claude Desktop (macOS): ~/Library/Application Support/Claude/claude_desktop_config.json"
  echo "  Claude Desktop (Linux): ~/.config/Claude/claude_desktop_config.json"
  echo "  Claude Code (project):  .mcp.json in project root"
  echo "  Claude Code (global):   ~/.claude/settings.json"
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
  echo "Get your API key at: https://finnhub.io/register"
fi

echo ""
echo "Available tools:"
echo "  - get_earnings_calendar   Earnings dates & EPS estimates"
echo "  - get_economic_calendar   CPI, PPI, FOMC, NFP, GDP..."
echo "  - get_company_news        Company news & corporate events"
echo "  - get_quote               Real-time stock quote"
echo ""
