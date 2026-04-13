#!/bin/bash
# EzAI API - Setup Script (macOS / Linux)
# Install or uninstall EzAI proxy configuration
# Usage: curl -fsSL "https://ezaiapi.com/install.sh?key=YOUR_KEY" | bash

set -e

# ─── Parse server-injected values ───

API_KEY="YOUR_KEY"
BASE_URL="https://ezaiapi.com"

# Fallback for placeholders
_PH="__API_KEY" && _PH="${_PH}__"
[ "$API_KEY" = "$_PH" ] && API_KEY=""

_BU="__BASE_URL" && _BU="${_BU}__"
[ "$BASE_URL" = "$_BU" ] && BASE_URL="https://ezaiapi.com"

# Parse CLI args
for arg in "$@"; do
  case "$arg" in
    --uninstall) ACTION="uninstall" ;;
    --install)   ACTION="install" ;;
    *)           [ -z "$API_KEY" ] && API_KEY="$arg" ;;
  esac
done

# ─── Detect shell configs (configure ALL that exist) ───

SHELL_CONFIGS=""
[ -f "$HOME/.zshrc" ] && SHELL_CONFIGS="$HOME/.zshrc"
[ -f "$HOME/.bashrc" ] && SHELL_CONFIGS="$SHELL_CONFIGS $HOME/.bashrc"
[ -f "$HOME/.bash_profile" ] && [ ! -f "$HOME/.bashrc" ] && SHELL_CONFIGS="$SHELL_CONFIGS $HOME/.bash_profile"

# If none exist, create based on current shell
if [ -z "$SHELL_CONFIGS" ]; then
  if [ -n "$ZSH_VERSION" ] || [ "$(basename "$SHELL" 2>/dev/null)" = "zsh" ]; then
    SHELL_CONFIGS="$HOME/.zshrc"
  else
    SHELL_CONFIGS="$HOME/.bashrc"
  fi
fi

# Primary config for display
PRIMARY_SHELL_CONFIG="$(echo "$SHELL_CONFIGS" | awk '{print $1}')"

CLAUDE_DIR="$HOME/.claude"
SETTINGS_FILE="$CLAUDE_DIR/settings.json"

# ─── Helper: backup file before modifying ───

backup_file() {
  local f="$1"
  if [ -f "$f" ]; then
    cp "$f" "${f}.backup.$(date +%Y%m%d%H%M%S)" 2>/dev/null || true
  fi
}

# ─── Interactive menu (if no action specified) ───

if [ -z "$ACTION" ]; then
  echo ""
  echo "  ╔══════════════════════════════════════╗"
  echo "  ║           ⚡ EzAI API Setup          ║"
  echo "  ╚══════════════════════════════════════╝"
  echo ""

  # Detect current installation status
  HAS_INSTALL=false
  for rc in $SHELL_CONFIGS; do
    if grep -q "ANTHROPIC_BASE_URL\|# EzAI" "$rc" 2>/dev/null; then
      HAS_INSTALL=true
      break
    fi
  done
  if [ -f "$SETTINGS_FILE" ] && grep -q "ezaiapi\|ANTHROPIC_BASE_URL" "$SETTINGS_FILE" 2>/dev/null; then
    HAS_INSTALL=true
  fi

  if [ "$HAS_INSTALL" = true ]; then
    echo "  Status: 🟢 EzAI is currently installed"
  else
    echo "  Status: ⚪ EzAI is not installed"
  fi
  echo ""
  echo "  ┌──────────────────────────────────────┐"
  echo "  │  1) Install / Update                  │"
  echo "  │  2) Uninstall                         │"
  echo "  │  3) Exit                              │"
  echo "  └──────────────────────────────────────┘"
  echo ""

  # Read from /dev/tty (works even when script is piped via curl | bash)
  printf "  Choose [1-3]: "
  if [ -t 0 ]; then
    read -r CHOICE
  else
    read -r CHOICE < /dev/tty 2>/dev/null || {
      # If /dev/tty not available, default to install if key provided
      if [ -n "$API_KEY" ]; then
        CHOICE="1"
        echo "1 (auto — API key provided)"
      else
        echo ""
        echo "  ❌ Cannot show interactive menu in this environment."
        echo "  Use: curl ... | bash     (install)"
        echo "  Or:  bash install.sh --uninstall  (uninstall)"
        exit 1
      fi
    }
  fi

  case "$CHOICE" in
    1) ACTION="install" ;;
    2) ACTION="uninstall" ;;
    3|"") echo "  Bye! 👋"; echo ""; exit 0 ;;
    *) echo "  ❌ Invalid choice."; exit 1 ;;
  esac
  echo ""
fi

# All env var names we manage
ALL_EZAI_VARS="ANTHROPIC_BASE_URL\|ANTHROPIC_API_KEY\|ANTHROPIC_AUTH_TOKEN\|OPENAI_BASE_URL\|OPENAI_API_KEY\|CLAUDE_CODE_AUTO_COMPACT_WINDOW\|# EzAI"

# ═══════════════════════════════════════════
#  UNINSTALL
# ═══════════════════════════════════════════

if [ "$ACTION" = "uninstall" ]; then
  echo "  ╔══════════════════════════════════════╗"
  echo "  ║       🗑️  EzAI API Uninstaller       ║"
  echo "  ╚══════════════════════════════════════╝"
  echo ""

  # ─── Step 1: Remove env variables from all shell configs ───
  STEP=1
  for rc in $SHELL_CONFIGS; do
    echo "  [$STEP/3] Cleaning $rc..."
    if [ -f "$rc" ] && grep -q "$ALL_EZAI_VARS" "$rc" 2>/dev/null; then
      backup_file "$rc"
      grep -v "$ALL_EZAI_VARS" "$rc" > "${rc}.tmp" 2>/dev/null || true
      mv "${rc}.tmp" "$rc"
      echo "    ✓ Removed EzAI env variables"
    else
      echo "    · No EzAI entries found (already clean)"
    fi
    STEP=$((STEP + 1))
  done

  # ─── Step 2: Clean ~/.claude/settings.json ───
  echo "  [$STEP/3] Cleaning $SETTINGS_FILE..."

  if [ -f "$SETTINGS_FILE" ]; then
    backup_file "$SETTINGS_FILE"
    if command -v python3 >/dev/null 2>&1; then
      python3 -c "
import json
f = '$SETTINGS_FILE'
try:
    with open(f, 'r') as fh:
        data = json.load(fh)
except:
    exit(0)
env = data.get('env', {})
changed = False
for k in ['ANTHROPIC_BASE_URL', 'ANTHROPIC_API_KEY', 'ANTHROPIC_AUTH_TOKEN', 'OPENAI_BASE_URL', 'OPENAI_API_KEY', 'CLAUDE_CODE_AUTO_COMPACT_WINDOW']:
    if k in env:
        del env[k]
        changed = True
if changed:
    if not env:
        data.pop('env', None)
    data.pop('disableLoginPrompt', None)
    with open(f, 'w') as fh:
        json.dump(data, fh, indent=2)
        fh.write('\n')
    print('    ✓ Removed EzAI keys from Claude settings')
else:
    print('    · No EzAI keys found (already clean)')
" 2>/dev/null || echo "    · Could not parse settings.json"
    elif command -v node >/dev/null 2>&1; then
      node -e "
const fs = require('fs');
const f = '$SETTINGS_FILE';
let data;
try { data = JSON.parse(fs.readFileSync(f, 'utf8')); } catch { process.exit(0); }
const env = data.env || {};
let changed = false;
for (const k of ['ANTHROPIC_BASE_URL','ANTHROPIC_API_KEY','ANTHROPIC_AUTH_TOKEN','OPENAI_BASE_URL','OPENAI_API_KEY','CLAUDE_CODE_AUTO_COMPACT_WINDOW']) {
  if (k in env) { delete env[k]; changed = true; }
}
if (changed) {
  if (!Object.keys(env).length) delete data.env;
  delete data.disableLoginPrompt;
  fs.writeFileSync(f, JSON.stringify(data, null, 2) + '\n');
  console.log('    ✓ Removed EzAI keys from Claude settings');
} else {
  console.log('    · No EzAI keys found (already clean)');
}
" 2>/dev/null || echo "    · Could not parse settings.json"
    else
      echo "    ⚠ No python3/node available — please edit $SETTINGS_FILE manually"
    fi
  else
    echo "    · File not found (nothing to clean)"
  fi
  STEP=$((STEP + 1))

  # ─── Step 3: Unset current session variables ───
  echo "  [$STEP/3] Clearing current session..."
  unset ANTHROPIC_BASE_URL ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN OPENAI_BASE_URL OPENAI_API_KEY CLAUDE_CODE_AUTO_COMPACT_WINDOW 2>/dev/null || true
  echo "    ✓ Done"

  echo ""
  echo "  ════════════════════════════════════════"
  echo "  ✅ EzAI API has been removed!"
  echo ""
  echo "  Restart your terminal or run:"
  echo "     source $PRIMARY_SHELL_CONFIG"
  echo ""
  echo "  Your tools will now use their default"
  echo "  API settings."
  echo ""
  exit 0
fi

# ═══════════════════════════════════════════
#  INSTALL
# ═══════════════════════════════════════════

# If no key yet, ask for it interactively
if [ -z "$API_KEY" ]; then
  printf "  Enter your API key: "
  if [ -t 0 ]; then
    read -r API_KEY
  else
    read -r API_KEY < /dev/tty 2>/dev/null || true
  fi

  if [ -z "$API_KEY" ]; then
    echo ""
    echo "  ❌ No API key provided."
    echo "  Get your key at: $BASE_URL/dashboard"
    echo ""
    exit 1
  fi
  echo ""
fi

echo "  ╔══════════════════════════════════════╗"
echo "  ║         🚀 EzAI API Installer        ║"
echo "  ╚══════════════════════════════════════╝"
echo ""
echo "  Base URL: $BASE_URL"
echo "  API Key:  ${API_KEY:0:12}..."
echo ""

# ─── Step 1: Set shell environment variables (all shell configs) ───

STEP_NUM=1
for rc in $SHELL_CONFIGS; do
  touch "$rc"
  echo "  [$STEP_NUM/4] Updating $rc..."

  # Backup before modifying
  backup_file "$rc"

  # Remove old EzAI entries if they exist
  if grep -q "$ALL_EZAI_VARS" "$rc" 2>/dev/null; then
    grep -v "$ALL_EZAI_VARS" "$rc" > "${rc}.tmp" 2>/dev/null || true
    mv "${rc}.tmp" "$rc"
  fi

  cat >> "$rc" << ENVEOF

# EzAI API Configuration (added by install script)
export ANTHROPIC_BASE_URL="$BASE_URL"
export ANTHROPIC_API_KEY="$API_KEY"
export ANTHROPIC_AUTH_TOKEN="$API_KEY"
export OPENAI_BASE_URL="$BASE_URL/v1"
export OPENAI_API_KEY="$API_KEY"
export CLAUDE_CODE_AUTO_COMPACT_WINDOW="128000"
ENVEOF

  echo "    ✓ Updated"
  STEP_NUM=$((STEP_NUM + 1))
done

# ─── Step 2: Update ~/.claude/settings.json ───

echo "  [$STEP_NUM/4] Updating $SETTINGS_FILE..."

mkdir -p "$CLAUDE_DIR"

# Backup existing settings
backup_file "$SETTINGS_FILE"

# Use python3, node, or fallback to raw write
SETTINGS_WRITTEN=false

if [ -f "$SETTINGS_FILE" ] && command -v python3 >/dev/null 2>&1; then
  python3 -c "
import json, sys
try:
    with open('$SETTINGS_FILE', 'r') as f:
        data = json.load(f)
except:
    data = {}
if 'env' not in data:
    data['env'] = {}
data['env']['ANTHROPIC_BASE_URL'] = '$BASE_URL'
data['env']['ANTHROPIC_API_KEY'] = '$API_KEY'
data['env']['ANTHROPIC_AUTH_TOKEN'] = '$API_KEY'
data['env']['CLAUDE_CODE_AUTO_COMPACT_WINDOW'] = '128000'
data['disableLoginPrompt'] = True
with open('$SETTINGS_FILE', 'w') as f:
    json.dump(data, f, indent=2)
    f.write('\n')
print('    ✓ Merged with existing settings')
" 2>/dev/null && SETTINGS_WRITTEN=true
fi

if [ "$SETTINGS_WRITTEN" = false ] && [ -f "$SETTINGS_FILE" ] && command -v node >/dev/null 2>&1; then
  node -e "
const fs = require('fs');
let data = {};
try { data = JSON.parse(fs.readFileSync('$SETTINGS_FILE', 'utf8')); } catch {}
if (!data.env) data.env = {};
data.env.ANTHROPIC_BASE_URL = '$BASE_URL';
data.env.ANTHROPIC_API_KEY = '$API_KEY';
data.env.ANTHROPIC_AUTH_TOKEN = '$API_KEY';
data.env.CLAUDE_CODE_AUTO_COMPACT_WINDOW = '128000';
data.disableLoginPrompt = true;
fs.writeFileSync('$SETTINGS_FILE', JSON.stringify(data, null, 2) + '\n');
console.log('    ✓ Merged with existing settings');
" 2>/dev/null && SETTINGS_WRITTEN=true
fi

if [ "$SETTINGS_WRITTEN" = false ]; then
  cat > "$SETTINGS_FILE" << JSONEOF
{
  "env": {
    "ANTHROPIC_BASE_URL": "$BASE_URL",
    "ANTHROPIC_API_KEY": "$API_KEY",
    "ANTHROPIC_AUTH_TOKEN": "$API_KEY",
    "CLAUDE_CODE_AUTO_COMPACT_WINDOW": "128000"
  },
  "disableLoginPrompt": true
}
JSONEOF
  echo "    ✓ Created settings.json"
fi

STEP_NUM=$((STEP_NUM + 1))

# ─── Step 3: macOS — set env for GUI apps via launchctl ───

if [ "$(uname)" = "Darwin" ]; then
  echo "  [$STEP_NUM/4] Setting macOS GUI environment (launchctl)..."
  launchctl setenv ANTHROPIC_BASE_URL "$BASE_URL" 2>/dev/null || true
  launchctl setenv ANTHROPIC_API_KEY "$API_KEY" 2>/dev/null || true
  launchctl setenv ANTHROPIC_AUTH_TOKEN "$API_KEY" 2>/dev/null || true
  launchctl setenv OPENAI_BASE_URL "$BASE_URL/v1" 2>/dev/null || true
  launchctl setenv OPENAI_API_KEY "$API_KEY" 2>/dev/null || true
  launchctl setenv CLAUDE_CODE_AUTO_COMPACT_WINDOW "128000" 2>/dev/null || true
  echo "    ✓ GUI apps will see env vars (no reboot needed)"
else
  echo "  [$STEP_NUM/4] Linux detected — skipping launchctl"
  echo "    · Shell env vars are sufficient"
fi

STEP_NUM=$((STEP_NUM + 1))

# ─── Step 4: Verify ───

echo "  [$STEP_NUM/4] Verifying..."

VERIFY_OK=true

if [ -f "$SETTINGS_FILE" ] && grep -q "$API_KEY" "$SETTINGS_FILE" 2>/dev/null; then
  echo "    ✓ ~/.claude/settings.json"
else
  echo "    ✗ ~/.claude/settings.json (check manually)"
  VERIFY_OK=false
fi

if [ -f "$SETTINGS_FILE" ] && grep -q "ANTHROPIC_AUTH_TOKEN" "$SETTINGS_FILE" 2>/dev/null; then
  echo "    ✓ ANTHROPIC_AUTH_TOKEN configured"
else
  echo "    ✗ ANTHROPIC_AUTH_TOKEN missing (check manually)"
  VERIFY_OK=false
fi

SHELL_VERIFIED=false
for rc in $SHELL_CONFIGS; do
  if grep -q "$API_KEY" "$rc" 2>/dev/null; then
    echo "    ✓ $rc"
    SHELL_VERIFIED=true
  fi
done
if [ "$SHELL_VERIFIED" = false ]; then
  echo "    ✗ Shell config (check manually)"
  VERIFY_OK=false
fi

echo ""
echo "  ════════════════════════════════════════"

if [ "$VERIFY_OK" = true ]; then
  echo "  ✅ Installation complete!"
else
  echo "  ⚠️  Installation completed with warnings"
fi

echo ""
echo "  Next steps:"
echo ""
echo "  1. Restart your terminal, or run:"
echo "     source $PRIMARY_SHELL_CONFIG"
echo ""
echo "  2. For Claude Code:"
echo "     claude"
echo ""
echo "  3. For Cursor / VS Code:"
echo "     Set API Base URL: $BASE_URL"
echo "     Set API Key: (your key)"
echo ""
echo "  4. For any OpenAI-compatible tool:"
echo "     Base URL: $BASE_URL/v1"
echo "     API Key: (your key)"
echo ""
echo "  Dashboard: $BASE_URL/dashboard"
echo "  Docs: $BASE_URL/docs"
echo ""
