import os
import shutil
import subprocess
from pathlib import Path

PHOTO_EXTS = {".jpg", ".jpeg", ".png", ".heic", ".webp", ".bmp", ".tif", ".tiff"}
VIDEO_EXTS = {".mp4", ".mov", ".m4v", ".avi", ".mkv", ".webm"}
MAX_PNG_BYTES = 80 * 1024 * 1024

def is_hidden(name: str) -> bool:
    return name.startswith(".")

def sanitize_prefix(prefix: str) -> str:
    blocked = set("\\/:*?\"<>|")
    cleaned = "".join(ch for ch in prefix if ch not in blocked).strip()
    return f"{cleaned} " if cleaned else ""

def find_ffmpeg() -> str | None:
    for candidate in ("/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", shutil.which("ffmpeg") or ""):
        if candidate and os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    return None

def scan_media(root: str) -> tuple[int, int]:
    photos = 0
    videos = 0
    for _, dirs, files in os.walk(root):
        dirs[:] = sorted([d for d in dirs if not is_hidden(d)])
        for name in sorted(files):
            if is_hidden(name):
                continue
            ext = Path(name).suffix.lower()
            if ext in PHOTO_EXTS:
                photos += 1
            elif ext in VIDEO_EXTS:
                videos += 1
    return photos, videos

def compress_png_if_needed(png_path: Path, emit) -> None:
    if not png_path.exists() or png_path.stat().st_size <= MAX_PNG_BYTES:
        return
    sips = "/usr/bin/sips"
    if not os.path.exists(sips):
        return
    for scale in (0.85, 0.7, 0.55, 0.4):
        tmp = png_path.with_suffix(".resize.png")
        try:
            out = subprocess.check_output([sips, "-g", "pixelWidth", str(png_path)], text=True)
            width = int(out.strip().splitlines()[-1].split()[-1])
            target_width = max(512, int(width * scale))
            subprocess.run(
                [sips, "--resampleWidth", str(target_width), str(png_path), "--out", str(tmp)],
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            shutil.move(str(tmp), str(png_path))
            if png_path.stat().st_size <= MAX_PNG_BYTES:
                emit({"event": "log", "message": f"[RESIZED] {png_path.name}"})
                return
        except Exception:
            if tmp.exists():
                tmp.unlink(missing_ok=True)

def convert_photo_to_png(src: Path, dst: Path, emit) -> bool:
    if src.suffix.lower() == ".png":
        shutil.copy2(src, dst)
        compress_png_if_needed(dst, emit)
        return True
    sips = "/usr/bin/sips"
    if os.path.exists(sips):
        res = subprocess.run(
            [sips, "-s", "format", "png", str(src), "--out", str(dst)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        if res.returncode == 0 and dst.exists():
            compress_png_if_needed(dst, emit)
            return True
    return False

def convert_video_to_mp4(src: Path, dst: Path, ffmpeg_bin: str | None) -> bool:
    if src.suffix.lower() == ".mp4":
        shutil.copy2(src, dst)
        return True
    if not ffmpeg_bin:
        return False
    res = subprocess.run(
        [ffmpeg_bin, "-y", "-i", str(src), "-c:v", "libx264", "-preset", "fast", "-crf", "20", "-c:a", "aac", str(dst)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return res.returncode == 0 and dst.exists()

def process_folder(folder: Path, ffmpeg_bin: str | None, sort_order: str, prefix: str, emit) -> int:
    entries = sorted(os.listdir(folder))
    photos = [folder / n for n in entries if not is_hidden(n) and (folder / n).is_file() and Path(n).suffix.lower() in PHOTO_EXTS]
    videos = [folder / n for n in entries if not is_hidden(n) and (folder / n).is_file() and Path(n).suffix.lower() in VIDEO_EXTS]
    total = len(photos) + len(videos)
    done = 0
    staged: list[tuple[Path, Path]] = []
    label = sanitize_prefix(prefix)

    if sort_order == "mixed":
        combined = []
        for n in entries:
            if is_hidden(n):
                continue
            p = folder / n
            if not p.is_file():
                continue
            ext = p.suffix.lower()
            if ext in PHOTO_EXTS:
                combined.append(("photo", p))
            elif ext in VIDEO_EXTS:
                combined.append(("video", p))
        batches = [("mixed", combined)]
    elif sort_order == "videos_first":
        batches = [("video", videos), ("photo", photos)]
    else:
        batches = [("photo", photos), ("video", videos)]

    seq = 1
    for kind, items in batches:
        for entry in items:
            if kind == "mixed":
                item_kind, item = entry
            else:
                item_kind, item = kind, entry
            if item_kind == "photo":
                tmp_dst = folder / f".cadence_tmp_{seq}.png"
                final_dst = folder / f"{label}{seq}.png"
                ok = convert_photo_to_png(item, tmp_dst, emit)
            else:
                tmp_dst = folder / f".cadence_tmp_{seq}.mp4"
                final_dst = folder / f"{label}{seq}.mp4"
                ok = convert_video_to_mp4(item, tmp_dst, ffmpeg_bin)
            if ok:
                staged.append((tmp_dst, final_dst))
                if item.resolve() != final_dst.resolve():
                    item.unlink(missing_ok=True)
                seq += 1
            done += 1
            emit({"event": "progress", "done": done, "total": max(1, total)})

    for tmp_dst, final_dst in staged:
        if final_dst.exists() and final_dst != tmp_dst:
            final_dst.unlink(missing_ok=True)
        if tmp_dst.exists():
            shutil.move(str(tmp_dst), str(final_dst))

    if staged:
        emit({"event": "log", "message": f"[SORTED] {folder.name} ({len(staged)} items)"})
    return len(staged)

def run_tree(root: str, sort_order: str, prefix: str, emit) -> None:
    root_path = Path(root)
    if not root_path.is_dir():
        emit({"event": "error", "message": "Invalid folder"})
        return
    ffmpeg_bin = find_ffmpeg()
    folders = [root_path]
    for cur, dirs, _ in os.walk(root_path):
        dirs[:] = sorted([d for d in dirs if not is_hidden(d)])
        for d in dirs:
            folders.append(Path(cur) / d)
    for folder in folders:
        process_folder(folder, ffmpeg_bin, sort_order, prefix, emit)
    emit({"event": "done"})
