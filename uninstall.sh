#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="$HOME/.agent-notification"
LEGACY_INSTALL_DIR="$HOME/.agent-notify"
BACKUP_DIR="$INSTALL_DIR/backups"
CLAUDE_SETTINGS="$HOME/.claude/settings.json"
CODEX_CONFIG="$HOME/.codex/config.toml"
GEMINI_SETTINGS="$HOME/.gemini/settings.json"
TARGET_NOTIFY="$INSTALL_DIR/notify.sh"
LEGACY_TARGET_NOTIFY="$LEGACY_INSTALL_DIR/notify.sh"

mkdir -p "$BACKUP_DIR"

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

if [ -f "$CLAUDE_SETTINGS" ]; then
  python3 - "$CLAUDE_SETTINGS" "$TARGET_NOTIFY" "$LEGACY_TARGET_NOTIFY" <<'PY'
import json
import sys
from pathlib import Path

settings_path = Path(sys.argv[1])
notify_path = sys.argv[2]
legacy_notify_path = sys.argv[3]
notify_cmd = f'"{notify_path}" claude'
legacy_notify_cmd = f'"{legacy_notify_path}" claude'

obj = json.loads(settings_path.read_text() or '{}')
if not isinstance(obj, dict):
    obj = {}

hooks = obj.get('hooks')
if isinstance(hooks, dict):
    stop_entries = hooks.get('Stop')
    if isinstance(stop_entries, list):
        new_entries = []
        for entry in stop_entries:
            if not isinstance(entry, dict):
                new_entries.append(entry)
                continue
            hs = entry.get('hooks')
            if isinstance(hs, list):
                filtered = []
                for h in hs:
                    if isinstance(h, dict) and h.get('type') == 'command' and h.get('command') in (notify_cmd, legacy_notify_cmd):
                        continue
                    filtered.append(h)
                if filtered:
                    entry['hooks'] = filtered
                    new_entries.append(entry)
            else:
                new_entries.append(entry)
        if new_entries:
            hooks['Stop'] = new_entries
        else:
            hooks.pop('Stop', None)
    if not hooks:
        obj.pop('hooks', None)

settings_path.write_text(json.dumps(obj, ensure_ascii=False, indent=2) + '\n')
PY
fi

if [ -f "$CODEX_CONFIG" ]; then
  python3 - "$CODEX_CONFIG" "$TARGET_NOTIFY" "$LEGACY_TARGET_NOTIFY" <<'PY'
import sys
from pathlib import Path

config_path = Path(sys.argv[1])
notify_path = sys.argv[2]
legacy_notify_path = sys.argv[3]
notify_line = f'notify = ["{notify_path}", "codex"]'
tui_notify_line = f'notifications = ["{notify_path}", "codex"]'
legacy_notify_line = f'notify = ["{legacy_notify_path}", "codex"]'
legacy_tui_notify_line = f'notifications = ["{legacy_notify_path}", "codex"]'

lines = config_path.read_text().splitlines()
out = []
in_tui = False

for line in lines:
    s = line.strip()
    if s.startswith('['):
        in_tui = (s == '[tui]')
        out.append(line)
        continue
    if not in_tui and s in (notify_line, legacy_notify_line):
        continue
    if in_tui and s in (tui_notify_line, legacy_tui_notify_line):
        continue
    out.append(line)

config_path.write_text('\n'.join(out).rstrip() + '\n')
PY
fi

if [ -f "$GEMINI_SETTINGS" ]; then
  python3 - "$GEMINI_SETTINGS" "$TARGET_NOTIFY" "$LEGACY_TARGET_NOTIFY" <<'PY'
import json
import sys
from pathlib import Path

settings_path = Path(sys.argv[1])
notify_path = sys.argv[2]
legacy_notify_path = sys.argv[3]
notify_cmd = f'"{notify_path}" gemini'
legacy_notify_cmd = f'"{legacy_notify_path}" gemini'

obj = json.loads(settings_path.read_text() or '{}')
if not isinstance(obj, dict):
    obj = {}

hooks = obj.get('hooks')
if isinstance(hooks, dict):
    after_agent = hooks.get('AfterAgent')
    if isinstance(after_agent, list):
        new_entries = []
        for entry in after_agent:
            if not isinstance(entry, dict):
                new_entries.append(entry)
                continue
            hs = entry.get('hooks')
            if isinstance(hs, list):
                filtered = []
                for h in hs:
                    if isinstance(h, dict) and h.get('type') == 'command' and h.get('command') in (notify_cmd, legacy_notify_cmd):
                        continue
                    filtered.append(h)
                if filtered:
                    entry['hooks'] = filtered
                    new_entries.append(entry)
            else:
                new_entries.append(entry)
        if new_entries:
            hooks['AfterAgent'] = new_entries
        else:
            hooks.pop('AfterAgent', None)
    if not hooks:
        obj.pop('hooks', None)

settings_path.write_text(json.dumps(obj, ensure_ascii=False, indent=2) + '\n')
PY
fi

rm -f "$TARGET_NOTIFY"
rm -f "$LEGACY_TARGET_NOTIFY"

echo "[agent-notification] 卸载完成"
