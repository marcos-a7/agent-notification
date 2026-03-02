#!/usr/bin/env bash
set -euo pipefail

AGENT="${1:-auto}"
LOG_DIR="$HOME/.agent-notification"
LOG_FILE="$LOG_DIR/notify.log"
mkdir -p "$LOG_DIR"

payload=""
if [ ! -t 0 ]; then
  payload="$(cat || true)"
fi

if [ "$AGENT" = "auto" ]; then
  if [ -n "${CLAUDE_PROJECT_DIR:-}" ] || [ -n "${CLAUDE_HOOK_EVENT_NAME:-}" ]; then
    AGENT="claude"
  else
    AGENT="codex"
  fi
fi

case "$AGENT" in
  claude)
    title="Claude Code 回复完成"
    ;;
  codex)
    title="Codex 回复完成"
    ;;
  gemini)
    title="Gemini CLI 回复完成"
    ;;
  *)
    title="Agent 回复完成"
    ;;
esac

msg="可继续输入。"
if [ -n "$payload" ]; then
  msg="可继续输入（事件已触发）。"
fi

{
  printf '[%s] agent=%s event=%s payload_len=%s\n' \
    "$(date '+%Y-%m-%d %H:%M:%S')" \
    "$AGENT" \
    "${CLAUDE_HOOK_EVENT_NAME:-}" \
    "${#payload}"
} >> "$LOG_FILE" 2>/dev/null || true

/usr/bin/osascript \
  -e 'on run argv' \
  -e 'display notification (item 2 of argv) with title (item 1 of argv)' \
  -e 'end run' \
  "$title" "$msg" >/dev/null 2>&1 || true

if [ "$AGENT" = "gemini" ]; then
  # Gemini hook expects JSON on stdout.
  printf '{}\n'
fi

exit 0
