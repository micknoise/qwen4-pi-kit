"""Run `omlx serve` with a smaller prefill chunk (oMLX 0.8.5 has no setting for it).
Nothing inside oMLX.app is modified. Override with OMLX_PREFILL_CHUNK."""
import os, sys
from omlx import settings as _s
CHUNK = int(os.environ.get("OMLX_PREFILL_CHUNK", "1024"))
_cls = next(c for c in vars(_s).values() if isinstance(c, type) and "to_scheduler_config" in vars(c))
_orig = _cls.to_scheduler_config
def _patched(self):
    cfg = _orig(self)
    assert hasattr(cfg, "prefill_step_size"), "oMLX changed: prefill_step_size is gone"
    cfg.prefill_step_size = CHUNK
    print(f"[launcher] prefill_step_size={CHUNK}", flush=True)
    return cfg
_cls.to_scheduler_config = _patched
from omlx.cli import main
sys.argv = ["omlx", "serve", *sys.argv[1:]]
main()
