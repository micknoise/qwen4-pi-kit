#!/bin/bash
# qwen4-pi-kit installer: oMLX + Qwen4-35B-A3B (4-bit MTP) + the pi coding agent, tuned for a 36 GB Apple Silicon MacBook.
# Safe to run again: finished steps are skipped and changed config files are backed up first.
set -euo pipefail

OMLX_VERSION="0.8.5"
PI_VERSION="1.5.0"
MODEL_ID="Qwen4-35B-A3B-oQ4e-fp16-mtp"
PORT=8000
CONTEXT=65536
EXTENDED=0
LOGIN=0
START=1

usage() {
  cat <<'EOF'
Usage: ./install.sh [--extended] [--login] [--port N] [--no-start]

  --extended   80K context instead of 64K. Raises the GPU memory limit to 30 GB,
               which asks for an administrator password.
  --login      start the model server every time you log in.
  --port N     serve on port N instead of 8000.
  --no-start   don't start the server at the end.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --extended) EXTENDED=1; CONTEXT=81920 ;;
    --login) LOGIN=1 ;;
    --port) PORT="$2"; shift ;;
    --no-start) START=0 ;;
    -h|--help) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
  shift
done

KIT="$(cd "$(dirname "$0")" && pwd)"
APP="$HOME/Applications/oMLX.app"
RES="$APP/Contents/Resources"
PYBASE="$RES/Python"
MODEL_DIR="$HOME/.omlx/models/$MODEL_ID"
LOCAL="$HOME/.local"
export PATH="$LOCAL/bin:$PATH"

step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
die() { printf '\n\033[31mStopped: %s\033[0m\n' "$*" >&2; exit 1; }

# oMLX's bundled Python, which has huggingface_hub; used for JSON edits and the model download.
opy() {
  PYTHONHOME="$PYBASE/cpython-3.11" PYTHONDONTWRITEBYTECODE=1 \
  PYTHONPATH="$RES:$PYBASE/framework-mlx-base/lib/python3.11/site-packages" \
  "$PYBASE/cpython-3.11/bin/python3" "$KIT/lib/configure.py" "$@"
}

# ---------------------------------------------------------------- checks
step "1/7 Checking this Mac"
[ "$(uname -m)" = "arm64" ] || die "this needs an Apple Silicon Mac (M1 or later)."
MACOS_MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
[ "$MACOS_MAJOR" -ge 15 ] || die "this needs macOS 15 (Sequoia) or later."
RAM_GB=$(( $(sysctl -n hw.memsize) / 1073741824 ))
FREE_GB=$(( $(df -k "$HOME" | awk 'NR==2 {print $4}') / 1048576 ))
echo "  $(sysctl -n machdep.cpu.brand_string), ${RAM_GB} GB memory, macOS $(sw_vers -productVersion), ${FREE_GB} GB free"
[ "$RAM_GB" -ge 32 ] || die "the model needs at least 32 GB of memory; this Mac has ${RAM_GB} GB."
[ "$RAM_GB" -ge 36 ] || echo "  Warning: only tested on 36 GB. With ${RAM_GB} GB, close other apps and expect less headroom."
if [ "$EXTENDED" = 1 ] && [ "$RAM_GB" -lt 36 ]; then die "--extended needs at least 36 GB of memory."; fi
if [ ! -f "$MODEL_DIR/model.safetensors.index.json" ]; then
  [ "$FREE_GB" -ge 60 ] || die "the model needs about 34 GB of disk, plus up to 20 GB of cache. Free at least 60 GB (you have ${FREE_GB} GB)."
fi

# ---------------------------------------------------------------- oMLX
step "2/7 oMLX $OMLX_VERSION (the model server)"
if [ -d "$APP" ]; then
  have="$(defaults read "$APP/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo unknown)"
  [ "$have" = "$OMLX_VERSION" ] || die "$APP is version $have. This kit is tested with $OMLX_VERSION only (its launcher patches that version). Move the app to the Bin and run this again."
  echo "  already installed"
else
  if [ "$MACOS_MAJOR" -ge 26 ]; then
    DMG="oMLX-$OMLX_VERSION-macos26-27.dmg"; SHA="fde2a188deaf4d80ba17a3c1d40723a05db0f90b07a33ddaa030c58d1bd49e39"
  else
    DMG="oMLX-$OMLX_VERSION-macos15-sequoia.dmg"; SHA="ff087eba871e4394dab2427b296c080e93c139c83cb438e8c7d861193b339e5b"
  fi
  TMP="$(mktemp -d)"
  echo "  downloading $DMG (about 400 MB)"
  curl -fL --progress-bar -o "$TMP/$DMG" "https://github.com/jundot/omlx/releases/download/v$OMLX_VERSION/$DMG"
  echo "$SHA  $TMP/$DMG" | shasum -a 256 -c - >/dev/null || die "the oMLX download does not match its published checksum."
  MNT="$(hdiutil attach -nobrowse -readonly -noautoopen "$TMP/$DMG" | awk -F'\t' '/\/Volumes\// {print $NF}' | tail -1)"
  mkdir -p "$HOME/Applications"
  ditto "$MNT/oMLX.app" "$APP"
  hdiutil detach -quiet "$MNT"
  rm -rf "$TMP"
  echo "  installed to $APP"
fi

# ---------------------------------------------------------------- model
step "3/7 The model: $MODEL_ID (34 GB)"
if opy model-ok "$MODEL_DIR"; then
  echo "  already downloaded"
else
  echo "  downloading to $MODEL_DIR"
  echo "  This takes a while. If it stops, run ./install.sh again and it carries on where it left off."
  mkdir -p "$MODEL_DIR"
  opy download "$MODEL_DIR"
  opy model-ok "$MODEL_DIR" || die "the download finished but some model files are missing. Run ./install.sh again."
fi

# ---------------------------------------------------------------- oMLX config
step "4/7 oMLX settings ($((CONTEXT / 1024))K context, port $PORT)"
opy omlx "$PORT" "$CONTEXT"
mkdir -p "$HOME/.omlx/launcher" "$HOME/.omlx/logs" "$HOME/Library/LaunchAgents"
install -m 755 "$KIT/files/serve.sh" "$HOME/.omlx/launcher/serve.sh"
install -m 644 "$KIT/files/serve_small_chunks.py" "$HOME/.omlx/launcher/serve_small_chunks.py"
RUN_AT_LOAD=false; [ "$LOGIN" = 1 ] && RUN_AT_LOAD=true
cat > "$HOME/Library/LaunchAgents/local.omlx-server.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>local.omlx-server</string>
  <key>ProgramArguments</key><array><string>/bin/sh</string><string>$HOME/.omlx/launcher/serve.sh</string></array>
  <key>RunAtLoad</key><$RUN_AT_LOAD/>
  <key>KeepAlive</key><false/>
  <key>ProcessType</key><string>Interactive</string>
  <key>WorkingDirectory</key><string>$HOME</string>
  <key>StandardOutPath</key><string>$HOME/.omlx/logs/serve.out</string>
  <key>StandardErrorPath</key><string>$HOME/.omlx/logs/serve.out</string>
</dict>
</plist>
EOF
for n in start stop; do
  name="Start oMLX"; [ $n = stop ] && name="Stop oMLX"
  sed "s/__PORT__/$PORT/g" "$KIT/files/$n-omlx.applescript" > "$HOME/.omlx/launcher/$n-omlx.applescript"
  rm -rf "$HOME/Applications/$name.app"
  osacompile -o "$HOME/Applications/$name.app" "$HOME/.omlx/launcher/$n-omlx.applescript" 2>&1 | grep -v "replacing existing signature" || true
done
echo "  made Start oMLX and Stop oMLX in $HOME/Applications"
[ "$LOGIN" = 1 ] && echo "  the server will start when you log in"

# ---------------------------------------------------------------- GPU limit
if [ "$EXTENDED" = 1 ]; then
  step "4b Raising the GPU memory limit (needs an administrator password)"
  LIMIT_MB=$(( RAM_GB * 1024 - 6144 ))
  PL="$(mktemp)"
  cat > "$PL" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>local.iogpu-wired-limit</string>
  <key>ProgramArguments</key><array><string>/usr/sbin/sysctl</string><string>iogpu.wired_limit_mb=$LIMIT_MB</string></array>
  <key>RunAtLoad</key><true/>
</dict>
</plist>
EOF
  sudo install -m 644 -o root -g wheel "$PL" /Library/LaunchDaemons/local.iogpu-wired-limit.plist
  sudo sysctl iogpu.wired_limit_mb="$LIMIT_MB" >/dev/null
  rm -f "$PL"
  echo "  GPU limit is now $((LIMIT_MB / 1024)) GB, and is set again at every startup"
fi

# ---------------------------------------------------------------- Node + pi
step "5/7 Node.js and pi $PI_VERSION"
node_ok() {
  command -v node >/dev/null 2>&1 || return 1
  v="$(node -v | tr -d v)"; maj="${v%%.*}"; rest="${v#*.}"; min="${rest%%.*}"
  [ "$maj" -gt 22 ] || { [ "$maj" -eq 22 ] && [ "$min" -ge 19 ]; }
}
if node_ok; then
  echo "  using Node $(node -v) at $(command -v node)"
else
  NV="$(curl -fsSL https://nodejs.org/dist/index.json | opy node-lts)"
  NT="node-$NV-darwin-arm64.tar.gz"
  TMP="$(mktemp -d)"
  echo "  downloading Node $NV into $LOCAL"
  curl -fL --progress-bar -o "$TMP/$NT" "https://nodejs.org/dist/$NV/$NT"
  curl -fsSL "https://nodejs.org/dist/$NV/SHASUMS256.txt" | grep " $NT\$" | sed "s|$NT|$TMP/$NT|" | shasum -a 256 -c - >/dev/null \
    || die "the Node download does not match its published checksum."
  mkdir -p "$LOCAL"
  tar -xzf "$TMP/$NT" -C "$LOCAL" --strip-components 1
  rm -rf "$TMP"
  node_ok || die "Node did not install correctly."
fi
for rc in "$HOME/.zprofile" "$HOME/.bash_profile"; do
  if ! grep -qs '\.local/bin' "$rc"; then
    printf '\n# Added by qwen4-pi-kit: pi and Node live here\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rc"
    echo "  added ~/.local/bin to your PATH in $(basename "$rc")"
  fi
done
if [ "$("$LOCAL/bin/pi" --version 2>/dev/null || true)" = "$PI_VERSION" ]; then
  echo "  pi $PI_VERSION already installed"
else
  npm install -g --prefix "$LOCAL" --no-fund --no-audit --loglevel=error "@earendil-works/pi-coding-agent@$PI_VERSION" >/dev/null
  echo "  installed pi $("$LOCAL/bin/pi" --version)"
fi

# ---------------------------------------------------------------- pi config
step "6/7 pi settings"
opy pi "$PORT" "$CONTEXT"
mkdir -p "$HOME/.pi/agent/extensions"
AG="$HOME/.pi/agent/AGENTS.md"
NEW="$(mktemp)"; sed "s/__CONTEXT_K__/$((CONTEXT / 1024))/" "$KIT/files/AGENTS.md" > "$NEW"
if [ -f "$AG" ] && ! cmp -s "$NEW" "$AG"; then
  cp "$AG" "$AG.bak-qwen4kit-$(date +%Y%m%d-%H%M%S)"; echo "  backed up your old AGENTS.md"
fi
install -m 644 "$NEW" "$AG"; rm -f "$NEW"
install -m 644 "$KIT/files/auto-continue.ts" "$HOME/.pi/agent/extensions/auto-continue.ts"
echo "  wrote $AG and extensions/auto-continue.ts"

# ---------------------------------------------------------------- start + check
step "7/7 Starting the server"
if [ "$START" = 0 ]; then
  echo "  skipped (--no-start). Start it with the Start oMLX app, then run ./check.sh"
elif curl -s -m 2 "http://127.0.0.1:$PORT/health" >/dev/null; then
  echo "  a server is already running on port $PORT. Restart it (Stop oMLX, then Start oMLX) to pick up new settings, then run ./check.sh"
else
  U="$(id -u)"
  launchctl print "gui/$U/local.omlx-server" >/dev/null 2>&1 && launchctl bootout "gui/$U/local.omlx-server" 2>/dev/null || true
  launchctl bootstrap "gui/$U" "$HOME/Library/LaunchAgents/local.omlx-server.plist"
  launchctl kickstart "gui/$U/local.omlx-server"
  printf '  waiting for it'
  for i in $(seq 60); do curl -s -m 2 "http://127.0.0.1:$PORT/health" >/dev/null && break; printf .; sleep 2; done
  echo
  "$KIT/check.sh" --port "$PORT"
fi

cat <<EOF

Done. Open a new Terminal window, go to a project folder and type:  pi
The first reply takes a minute or so while the model loads.
EOF
