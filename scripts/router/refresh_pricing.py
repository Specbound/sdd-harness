"""scripts/router/refresh_pricing.py — keep the worker's pricing catalogue present and fresh.

The router worker (`server.py`) refuses to start without
`<harness>/.dashboard/models-pricing-history.json` (config.py `discover_models`),
and treats a snapshot older than 28 days as stale. That file is git-ignored and
was only ever written by `scripts/utils/dashboard.py` when someone opened the
dashboard — so on every fresh clone the worker died at startup, the sentinel fell
through to the upstream, and no request was ever routed.

This writes the same file in the same shape as dashboard.py's
`load_or_refresh_pricing_history()` (one `{"fetched_at", "models"}` snapshot per
change, keys `<provider>/<model>`), from the same source (models.dev). It is a
second call site, not an import: dashboard.py is a 7k-line module with import-time
side effects, and the router keeps zero shared failure surface with it.

Usage: refresh_pricing.py [--max-age-days N]   (default 7)
Exit 0 when the catalogue is fresh (or was refreshed), 1 when it could not be
fetched and no fresh copy exists. Stdlib only; never raises.
"""

from __future__ import annotations

import argparse
import datetime as _dt
import json
import sys
from pathlib import Path
from urllib.request import Request, urlopen

SOURCE_URL = "https://models.dev/api.json"
FETCH_TIMEOUT_S = 10


def harness_root() -> Path | None:
    """Directory owning both `projects.txt` and `install.sh` — same discovery as
    config.py `_harness_root`, so both name the same catalogue file."""
    for parent in Path(__file__).resolve().parents:
        if (parent / "projects.txt").is_file() and (parent / "install.sh").is_file():
            return parent
    return None


def _load_snapshots(path: Path) -> list:
    try:
        snapshots = json.loads(path.read_text(encoding="utf-8")).get("snapshots") or []
    except (OSError, ValueError, AttributeError):
        return []
    return snapshots if isinstance(snapshots, list) else []


def _age(snapshot: dict) -> _dt.timedelta | None:
    fetched_at = snapshot.get("fetched_at") if isinstance(snapshot, dict) else None
    if not fetched_at:
        return None
    try:
        fetched = _dt.datetime.fromisoformat(str(fetched_at))
    except ValueError:
        return None
    if fetched.tzinfo is None:
        fetched = fetched.replace(tzinfo=_dt.UTC)
    return _dt.datetime.now(_dt.UTC) - fetched


def _fetch_models() -> dict:
    request = Request(SOURCE_URL, headers={"User-Agent": "sdd-harness-router/1.0"})
    with urlopen(request, timeout=FETCH_TIMEOUT_S) as response:
        raw = json.loads(response.read())
    models = {}
    for provider_id, provider in raw.items():
        if not isinstance(provider, dict) or not isinstance(provider.get("models"), dict):
            continue
        for model_id, model in provider["models"].items():
            cost = model.get("cost") if isinstance(model, dict) else None
            if cost:
                models[f"{provider_id}/{model_id}"] = {
                    "input": float(cost.get("input", 0)),
                    "output": float(cost.get("output", 0)),
                    "cache_read": float(cost.get("cache_read", 0)),
                    "cache_write": float(cost.get("cache_write", 0)),
                }
    return models


def refresh(path: Path, max_age: _dt.timedelta) -> tuple[bool, str]:
    snapshots = _load_snapshots(path)
    age = _age(snapshots[-1]) if snapshots else None
    if age is not None and age <= max_age:
        return True, f"pricing catalogue fresh ({path})"
    try:
        models = _fetch_models()
    except Exception as exc:  # noqa: BLE001 — any fetch/parse failure means "not refreshed"
        return False, f"pricing catalogue refresh failed ({SOURCE_URL}): {exc}"
    if not models:
        return False, f"pricing catalogue refresh failed: {SOURCE_URL} returned no priced models"
    now = _dt.datetime.now(_dt.UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    if snapshots and isinstance(snapshots[-1], dict) and snapshots[-1].get("models") == models:
        snapshots[-1]["fetched_at"] = now
    else:
        snapshots.append({"fetched_at": now, "models": models})
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(".json.tmp")
        tmp.write_text(json.dumps({"snapshots": snapshots}, indent=2), encoding="utf-8")
        tmp.replace(path)
    except OSError as exc:
        return False, f"pricing catalogue write failed ({path}): {exc}"
    return True, f"pricing catalogue refreshed ({path})"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--max-age-days", type=float, default=7.0)
    args = parser.parse_args(argv)
    root = harness_root()
    if root is None:
        print(f"cannot locate harness root (projects.txt + install.sh) from {__file__}", file=sys.stderr)
        return 1
    path = root / ".dashboard" / "models-pricing-history.json"
    ok, message = refresh(path, _dt.timedelta(days=args.max_age_days))
    print(message, file=sys.stderr if not ok else sys.stdout)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
