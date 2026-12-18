#!/bin/sh
# Start the oMLX server for Qwen4 with 1024-token prefill chunks (lower peak memory).
# Installed to ~/.omlx/launcher/serve.sh by qwen4-pi-kit. Port and paths come from ~/.omlx/settings.json.
R="$HOME/Applications/oMLX.app/Contents/Resources"; P="$R/Python"
export PYTHONHOME="$P/cpython-3.11" PYTHONDONTWRITEBYTECODE=1
export PYTHONPATH="$R:$P/framework-mlx-base/lib/python3.11/site-packages"
export OMLX_BASE_PATH="$HOME/.omlx"
exec "$PYTHONHOME/bin/python3" "$HOME/.omlx/launcher/serve_small_chunks.py" "$@"
