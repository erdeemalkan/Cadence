# Architecture

Cadence uses a clean two-layer architecture so users get a native macOS app with zero external Python GUI dependencies.

```
┌─────────────────────────────────────────────────────┐
│              SwiftUI / AppKit Frontend              │
│   Liquid Glass HUD • Sort Menu • Prefix • Live Log  │
│              src/swift/CadenceApp.swift             │
└──────────────────────────┬──────────────────────────┘
                           │ spawns Process (JSON events)
                           ▼
┌─────────────────────────────────────────────────────┐
│                 Python Media Engine                 │
│   src/python/cadence_engine.py (CLI JSON bridge)    │
│   src/python/cadence_core.py (scan, convert, sort)  │
└──────────────┬───────────────────────────┬──────────┘
               │                           │
               ▼                           ▼
        /usr/bin/sips                   ffmpeg
   (Photo -> PNG, <=80 MB)          (Video -> MP4)
```

## Event Protocol

The Swift frontend communicates with `cadence_engine.py` via newline-delimited JSON on `stdout`:

- `scan`: `{"event": "scan", "photos": 12, "videos": 4}`
- `progress`: `{"event": "progress", "done": 3, "total": 16}`
- `log`: `{"event": "log", "message": "[SORTED] Vacation (16 items)"}`
- `done`: `{"event": "done"}`
- `error`: `{"event": "error", "message": "Invalid folder"}`
