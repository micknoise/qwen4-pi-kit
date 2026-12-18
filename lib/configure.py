"""JSON and download helpers for install.sh. Run with oMLX's bundled Python.

Usage:
  configure.py omlx PORT CONTEXT     merge the kit's settings into ~/.omlx
  configure.py pi PORT CONTEXT       merge the provider and defaults into ~/.pi/agent
  configure.py model-ok DIR          exit 0 if every model file listed in the index is present
  configure.py download DIR          download the pinned model into DIR (resumes)
  configure.py node-lts              read nodejs.org/dist/index.json on stdin, print the newest LTS version
  configure.py api-key               print the oMLX API key
"""
import json, os, secrets, shutil, sys, time
from pathlib import Path

MODEL_REPO = "evsinlb/Qwen4-35B-A3B-oQ4e-fp16-mtp"
MODEL_REVISION = "64039130d1c104b2aedbe5a77b6616d0f33ed1cf"
MODEL_ID = "Qwen4-35B-A3B-oQ4e-fp16-mtp"
MAX_TOKENS = 16384      # output limit per reply, thinking included; stops runaway thinking
RESERVE_TOKENS = 16384  # pi summarises when context passes CONTEXT - RESERVE

HOME = Path.home()
OMLX = HOME / ".omlx"
PI = HOME / ".pi" / "agent"
STAMP = time.strftime("%Y%m%d-%H%M%S")


def load(path):
    if not path.exists():
        return {}
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def save(path, data, mode=0o600):
    """Write JSON, keeping a dated backup of the old file if anything changed."""
    text = json.dumps(data, indent=2) + "\n"
    if path.exists():
        if load(path) == data:
            return
        backup = path.with_name(f"{path.name}.bak-qwen4kit-{STAMP}")
        shutil.copy2(path, backup)
        print(f"  backed up {path} to {backup.name}")
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(text, encoding="utf-8")
    os.chmod(tmp, mode)
    os.replace(tmp, path)
    print(f"  wrote {path}")


def merge(dst, src):
    for k, v in src.items():
        if isinstance(v, dict) and isinstance(dst.get(k), dict):
            merge(dst[k], v)
        else:
            dst[k] = v
    return dst


def omlx(port, context):
    s = load(OMLX / "settings.json")
    s.setdefault("version", "1.0")
    models = str(OMLX / "models")
    merge(s, {
        "server": {"host": "127.0.0.1", "port": port},
        "model": {"model_dirs": [models], "model_dir": models},
        # Tested on a 36 GB M3 Pro: stop a request before memory runs out instead of swapping hard.
        "memory": {"prefill_memory_guard": True, "memory_guard_tier": "aggressive"},
        # One request at a time: two long prompts at once do not fit in memory.
        "scheduler": {"max_concurrent_requests": 1},
        "cache": {"enabled": True, "ssd_cache_max_size": "20GB"},
    })
    auth = s.setdefault("auth", {})
    if not auth.get("api_key"):
        auth["api_key"] = "omlx-" + secrets.token_hex(16)
        print("  generated a new oMLX API key")
    save(OMLX / "settings.json", s)

    m = load(OMLX / "model_settings.json")
    m.setdefault("version", 3)
    merge(m.setdefault("models", {}), {MODEL_ID: {
        "max_context_window": context,
        "temperature": 1.0, "top_p": 0.95, "top_k": 20,   # sampling used in testing
        "qwen4_ple_ssd_offload": True,                    # "SSD N-gram Offload": keeps the 12 GB n-gram table on disk
        "turboquant_kv_enabled": True,                    # 8-bit KV cache
        "turboquant_kv_scheme": "affine8",
        "turboquant_kv_bits": 8.0,
        "turboquant_skip_last": True,
        "mtp_enabled": True,                              # multi-token prediction: faster decoding
        "trust_remote_code": True,
    }})
    save(OMLX / "model_settings.json", m, 0o644)


def pi(port, context):
    key = load(OMLX / "settings.json").get("auth", {}).get("api_key")
    if not key:
        sys.exit("no oMLX API key: run the oMLX step first")
    models = load(PI / "models.json")
    models.setdefault("providers", {})["omlx"] = {
        "api": "openai-completions",
        "apiKey": key,
        "baseUrl": f"http://127.0.0.1:{port}/v1",
        "compat": {
            "supportsDeveloperRole": False,
            "supportsReasoningEffort": True,
            "thinkingFormat": "openai",
            "maxTokensField": "max_tokens",
        },
        "models": [{
            "id": MODEL_ID,
            "name": "Qwen4-35B-A3B (oMLX 4-bit)",
            "reasoning": True,
            # oMLX understands off/low/high/xhigh; map pi's levels onto those.
            "thinkingLevelMap": {"off": "off", "minimal": None, "low": "low", "medium": "high",
                                 "high": "high", "xhigh": "xhigh", "max": None},
            "input": ["text", "image"],
            "contextWindow": context,
            "maxTokens": MAX_TOKENS,
        }],
    }
    save(PI / "models.json", models)

    s = load(PI / "settings.json")
    merge(s, {
        "defaultProvider": "omlx",
        "defaultModel": MODEL_ID,
        "defaultThinkingLevel": "low",  # higher levels think for minutes and eat the context
        "compaction": {"modelOverrides": {f"omlx/{MODEL_ID}": {"reserveTokens": RESERVE_TOKENS}}},
    })
    save(PI / "settings.json", s)


def model_ok(d):
    d = Path(d)
    try:
        index = load(d / "model.safetensors.index.json")
    except (OSError, ValueError):
        return False
    shards = set(index.get("weight_map", {}).values())
    need = shards | {"config.json", "tokenizer_config.json"}
    return bool(shards) and all((d / f).is_file() and (d / f).stat().st_size > 0 for f in need)


def download(d):
    from huggingface_hub import snapshot_download
    snapshot_download(repo_id=MODEL_REPO, revision=MODEL_REVISION, local_dir=d)


def main():
    cmd, args = sys.argv[1], sys.argv[2:]
    if cmd == "omlx":
        omlx(int(args[0]), int(args[1]))
    elif cmd == "pi":
        pi(int(args[0]), int(args[1]))
    elif cmd == "model-ok":
        sys.exit(0 if model_ok(args[0]) else 1)
    elif cmd == "download":
        download(args[0])
    elif cmd == "node-lts":
        print(next(r["version"] for r in json.load(sys.stdin) if r.get("lts")))
    elif cmd == "api-key":
        print(load(OMLX / "settings.json")["auth"]["api_key"])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
