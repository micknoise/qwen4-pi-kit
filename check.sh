#!/bin/bash
# Checks the Qwen4 server is up and answering, and that pi is installed and pointed at it.
set -uo pipefail
PORT=8000
[ "${1:-}" = "--port" ] && PORT="$2"
KIT="$(cd "$(dirname "$0")" && pwd)"
RES="$HOME/Applications/oMLX.app/Contents/Resources"; PYBASE="$RES/Python"
py() { PYTHONHOME="$PYBASE/cpython-3.11" "$PYBASE/cpython-3.11/bin/python3" -I "$@"; }
ok() { printf '  \033[32mok\033[0m    %s\n' "$*"; }
bad() { printf '  \033[31mFAIL\033[0m  %s\n' "$*"; FAILED=1; }
FAILED=0
URL="http://127.0.0.1:$PORT"

echo "Checking the server on port $PORT"
if curl -s -m 3 "$URL/health" | grep -q healthy; then ok "server is running"; else
  bad "server is not running: open Start oMLX in your home folder's Applications folder"; exit 1; fi

KEY="$(py -c 'import json,pathlib; print(json.load(open(pathlib.Path.home()/".omlx/settings.json"))["auth"]["api_key"])')"
MODEL="Qwen4-35B-A3B-oQ4e-fp16-mtp"
if curl -s -m 5 -H "Authorization: Bearer $KEY" "$URL/v1/models" | grep -q "$MODEL"; then ok "model $MODEL is available"; else bad "model $MODEL is not listed"; fi

echo "  asking the model a short question (the first time, loading takes up to a minute)..."
T0=$(date +%s)
R="$(curl -s -m 300 -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' "$URL/v1/chat/completions" \
  -d "{\"model\":\"$MODEL\",\"max_tokens\":400,\"reasoning_effort\":\"low\",\"messages\":[{\"role\":\"user\",\"content\":\"Reply with exactly: ready\"}]}")"
T1=$(date +%s)
ANS="$(printf '%s' "$R" | py -c 'import json,sys
try:
    d=json.load(sys.stdin); print(d["choices"][0]["message"]["content"].strip()[:60], d["usage"]["completion_tokens"])
except Exception as e: print("ERROR", str(e)[:200])')"
case "$ANS" in
  ERROR*) bad "no answer: $(printf '%s' "$R" | head -c 300)" ;;
  *) ok "model answered \"${ANS% *}\" in $((T1 - T0)) s" ;;
esac

echo "Checking pi"
PI="$HOME/.local/bin/pi"
if [ -x "$PI" ]; then ok "pi $("$PI" --version) is installed"; else bad "pi is not installed in ~/.local/bin"; fi
if grep -qs "127.0.0.1:$PORT" "$HOME/.pi/agent/models.json" && grep -qs "$KEY" "$HOME/.pi/agent/models.json"; then
  ok "pi is set up to use this server"
else bad "pi's models.json does not point at this server: run ./install.sh again"; fi
grep -qs '"defaultModel": "'"$MODEL" "$HOME/.pi/agent/settings.json" && ok "Qwen4 is pi's default model" || echo "  note  Qwen4 is not pi's default model; pick it with /model inside pi"
command -v pi >/dev/null 2>&1 || echo "  note  open a new Terminal window so the pi command is found"

[ "$FAILED" = 0 ] && echo "All good." || { echo "Something is wrong; see above. The server log is ~/.omlx/logs/serve.out"; exit 1; }
