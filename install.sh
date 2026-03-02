#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTALL_DIR="$HOME/.agent-notification"
LEGACY_INSTALL_DIR="$HOME/.agent-notify"
BACKUP_DIR="$INSTALL_DIR/backups"
CLAUDE_SETTINGS="$HOME/.claude/settings.json"
CODEX_CONFIG="$HOME/.codex/config.toml"
GEMINI_SETTINGS="$HOME/.gemini/settings.json"
TARGET_NOTIFY="$INSTALL_DIR/notify.sh"
LEGACY_NOTIFY="$LEGACY_INSTALL_DIR/notify.sh"

mkdir -p "$INSTALL_DIR" "$BACKUP_DIR" "$HOME/.claude" "$HOME/.codex" "$HOME/.gemini"

backup_file() {
  local f="$1"
  local ts
  ts="$(date +%Y%m%d-%H%M%S)"
  if [ -f "$f" ]; then
    cp "$f" "$BACKUP_DIR/$(basename "$f").$ts.bak"
  fi
}

backup_file "$CLAUDE_SETTINGS"
backup_file "$CODEX_CONFIG"
backup_file "$GEMINI_SETTINGS"

cp "$SCRIPT_DIR/notify.sh" "$TARGET_NOTIFY"
chmod +x "$TARGET_NOTIFY"

if [ ! -f "$CLAUDE_SETTINGS" ]; then
  printf '{}\n' > "$CLAUDE_SETTINGS"
fi

python3 - "$CLAUDE_SETTINGS" "$TARGET_NOTIFY" "$LEGACY_NOTIFY" <<'PY'
import json
import sys
from pathlib import Path

settings_path = Path(sys.argv[1])
notify_path = sys.argv[2]
legacy_notify_path = sys.argv[3]
notify_cmd = f'"{notify_path}" claude'
legacy_cmd = f'"{legacy_notify_path}" claude'

data = json.loads(settings_path.read_text() or '{}')
if not isinstance(data, dict):
    data = {}

hooks = data.setdefault("hooks", {})
stop_entries = hooks.get("Stop")
if not isinstance(stop_entries, list):
    stop_entries = []

entry = None
for item in stop_entries:
    if isinstance(item, dict) and item.get("matcher") == ".*" and isinstance(item.get("hooks"), list):
        entry = item
        break

if entry is None:
    entry = {"matcher": ".*", "hooks": []}
    stop_entries.append(entry)

exists = False
filtered = []
for h in entry["hooks"]:
    if isinstance(h, dict) and h.get("type") == "command" and h.get("command") in (notify_cmd, legacy_cmd):
        continue
    filtered.append(h)
entry["hooks"] = filtered
exists = False

if not exists:
    entry["hooks"].append({"type": "command", "command": notify_cmd, "timeout": 5})

hooks["Stop"] = stop_entries
settings_path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
PY

if [ ! -f "$CODEX_CONFIG" ]; then
  : > "$CODEX_CONFIG"
fi

python3 - "$CODEX_CONFIG" "$TARGET_NOTIFY" <<'PY'
import sys
from pathlib import Path

config_path = Path(sys.argv[1])
notify_path = sys.argv[2]
notify_line = f'notify = ["{notify_path}", "codex"]'
tui_notify_line = f'notifications = ["{notify_path}", "codex"]'

lines = config_path.read_text().splitlines()
out = []
in_tui = False
have_tui = False
injected_tui = False

for line in lines:
    s = line.strip()

    if s.startswith("["):
        if in_tui and not injected_tui:
            out.append(tui_notify_line)
            injected_tui = True
        in_tui = (s == "[tui]")
        if in_tui:
            have_tui = True
        out.append(line)
        continue

    if in_tui and s.startswith("notifications = "):
        if not injected_tui:
            out.append(tui_notify_line)
            injected_tui = True
        continue

    if not in_tui and s.startswith("notify = "):
        continue

    out.append(line)

if in_tui and not injected_tui:
    out.append(tui_notify_line)

if not have_tui:
    if out and out[-1].strip() != "":
        out.append("")
    out.append("[tui]")
    out.append(tui_notify_line)

insert_at = len(out)
for i, line in enumerate(out):
    if line.strip().startswith("["):
        insert_at = i
        break

out.insert(insert_at, notify_line)

if insert_at + 1 < len(out) and out[insert_at + 1].strip() != "":
    out.insert(insert_at + 1, "")

config_path.write_text("\n".join(out).rstrip() + "\n")
PY

if [ ! -f "$GEMINI_SETTINGS" ]; then
  printf '{}\n' > "$GEMINI_SETTINGS"
fi

python3 - "$GEMINI_SETTINGS" "$TARGET_NOTIFY" "$LEGACY_NOTIFY" <<'PY'
import json
import sys
from pathlib import Path

settings_path = Path(sys.argv[1])
notify_path = sys.argv[2]
legacy_notify_path = sys.argv[3]
notify_cmd = f'"{notify_path}" gemini'
legacy_cmd = f'"{legacy_notify_path}" gemini'

data = json.loads(settings_path.read_text() or '{}')
if not isinstance(data, dict):
    data = {}

hooks = data.setdefault("hooks", {})
after_agent = hooks.get("AfterAgent")
if not isinstance(after_agent, list):
    after_agent = []

entry = None
for item in after_agent:
    if isinstance(item, dict) and item.get("matcher") == "*" and isinstance(item.get("hooks"), list):
        entry = item
        break

if entry is None:
    entry = {"matcher": "*", "hooks": []}
    after_agent.append(entry)

exists = False
filtered = []
for h in entry["hooks"]:
    if isinstance(h, dict) and h.get("type") == "command" and h.get("command") in (notify_cmd, legacy_cmd):
        continue
    filtered.append(h)
entry["hooks"] = filtered
exists = False

if not exists:
    entry["hooks"].append({"type": "command", "command": notify_cmd})

hooks["AfterAgent"] = after_agent
settings_path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
PY

echo "[agent-notification] 安装完成"
echo "- Claude Hook: $CLAUDE_SETTINGS"
echo "- Codex Notify: $CODEX_CONFIG"
echo "- Gemini Hook: $GEMINI_SETTINGS"
echo "- Notify Script: $TARGET_NOTIFY"
