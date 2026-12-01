#!/usr/bin/env python3
"""
Prepare offline bundled assets for Notch Quran:
1. SIL-licensed Figtree TTF fonts (Regular, Medium, SemiBold) -> Resources/Fonts/
2. Chapter metadata (chapters.json) & Hilali & Khan English translation (ID 203,
   <sup> footnote tags stripped) -> Resources/Data/
3. Abu Bakr al-Shatri audio for all 114 surahs encoded to 32 kbps mono AAC .m4a
   -> Resources/Audio/abu_bakr_shatri/ + exact millisecond timestamps.json.

Use --sample-only for fast dev testing (Surahs 1, 18, 112-114 audio).
"""

import argparse
import concurrent.futures
import html
import json
import os
import re
import shutil
import ssl
import subprocess
import tempfile
import time
import urllib.request
from pathlib import Path
from typing import Dict, List, Optional, Tuple


API_BASE = "https://api.quran.com/api/v4"
AUDIO_CDN_BASE = "https://verses.quran.com/"
SAMPLE_SURAHS = [1, 18, 112, 113, 114]

FONT_URLS = {
    "Figtree-Regular.ttf": [
        "https://raw.githubusercontent.com/erikdkennedy/figtree/master/fonts/ttf/Figtree-Regular.ttf",
        "https://raw.githubusercontent.com/google/fonts/main/ofl/figtree/static/Figtree-Regular.ttf",
    ],
    "Figtree-Medium.ttf": [
        "https://raw.githubusercontent.com/erikdkennedy/figtree/master/fonts/ttf/Figtree-Medium.ttf",
        "https://raw.githubusercontent.com/google/fonts/main/ofl/figtree/static/Figtree-Medium.ttf",
    ],
    "Figtree-SemiBold.ttf": [
        "https://raw.githubusercontent.com/erikdkennedy/figtree/master/fonts/ttf/Figtree-SemiBold.ttf",
        "https://raw.githubusercontent.com/google/fonts/main/ofl/figtree/static/Figtree-SemiBold.ttf",
    ],
}

SUP_RE = re.compile(r"<sup[^>]*>.*?</sup>", re.IGNORECASE | re.DOTALL)
TAG_RE = re.compile(r"<[^>]+>")
WS_RE = re.compile(r"\s+")


def find_ffmpeg() -> str:
    for candidate in (
        shutil.which("ffmpeg"),
        "/opt/homebrew/bin/ffmpeg",
        "/usr/local/bin/ffmpeg",
    ):
        if candidate and Path(candidate).is_file():
            return candidate
    raise RuntimeError(
        "ffmpeg not found. Install via Homebrew (`brew install ffmpeg`) and retry."
    )


def detect_aac_encoder_args(ffmpeg_bin: str) -> List[str]:
    """Prefer Apple AudioToolbox or libfdk_aac for 32 kbps mono AAC."""
    proc = subprocess.run(
        [ffmpeg_bin, "-hide_banner", "-encoders"],
        capture_output=True,
        text=True,
        check=True,
    )
    encoders = proc.stdout
    candidates: List[List[str]] = []
    if " libfdk_aac " in encoders:
        candidates.append(["-c:a", "libfdk_aac", "-profile:a", "aac_he", "-b:a", "32k", "-ac", "1", "-ar", "44100"])
    if " aac_at " in encoders:
        candidates.append(["-c:a", "aac_at", "-b:a", "32k", "-ac", "1", "-ar", "44100"])
    candidates.append(["-c:a", "aac", "-b:a", "32k", "-ac", "1", "-ar", "44100"])

    for args in candidates:
        test = subprocess.run(
            [
                ffmpeg_bin,
                "-y",
                "-loglevel",
                "error",
                "-f",
                "lavfi",
                "-i",
                "anullsrc=r=44100:cl=mono",
                "-t",
                "0.1",
                *args,
                "-f",
                "mp4",
                os.devnull,
            ],
            capture_output=True,
        )
        if test.returncode == 0:
            return args
    return candidates[-1]


def build_ssl_context() -> ssl.SSLContext:
    for cafile in (
        "/opt/homebrew/etc/ca-certificates/cert.pem",
        "/etc/ssl/cert.pem",
    ):
        if Path(cafile).is_file():
            return ssl.create_default_context(cafile=cafile)
    return ssl.create_default_context()


_SSL_CTX = build_ssl_context()


def http_get_bytes(url: str, retries: int = 5) -> bytes:
    last_err: Optional[Exception] = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(
                url,
                headers={"User-Agent": "NotchQuran-AssetBuilder/1.0"},
            )
            with urllib.request.urlopen(req, timeout=60, context=_SSL_CTX) as resp:
                return resp.read()
        except Exception as err:
            last_err = err
            time.sleep(0.8 * (attempt + 1))
    raise RuntimeError(f"Failed GET {url}: {last_err}")


def http_get_json(url: str) -> dict:
    return json.loads(http_get_bytes(url).decode("utf-8"))


def strip_footnotes(raw_html: str) -> str:
    cleaned = SUP_RE.sub("", raw_html)
    cleaned = TAG_RE.sub("", cleaned)
    cleaned = html.unescape(cleaned)
    cleaned = WS_RE.sub(" ", cleaned).strip()
    return cleaned


def download_fonts(fonts_dir: Path) -> None:
    fonts_dir.mkdir(parents=True, exist_ok=True)
    for filename, urls in FONT_URLS.items():
        dest = fonts_dir / filename
        if dest.exists() and dest.stat().st_size > 10_000:
            print(f"[fonts] {filename} already exists, skipping.")
            continue
        downloaded = False
        for url in urls:
            try:
                data = http_get_bytes(url)
                if len(data) > 10_000:
                    dest.write_bytes(data)
                    print(f"[fonts] Downloaded {filename} ({len(data):,} bytes)")
                    downloaded = True
                    break
            except Exception as exc:
                print(f"[fonts] Warning: {url} failed ({exc})")
        if not downloaded:
            raise RuntimeError(f"Could not download required font: {filename}")


def fetch_chapters(data_dir: Path) -> List[dict]:
    data_dir.mkdir(parents=True, exist_ok=True)
    out_path = data_dir / "chapters.json"
    if out_path.exists() and out_path.stat().st_size > 10_000:
        return json.loads(out_path.read_text(encoding="utf-8"))

    payload = http_get_json(f"{API_BASE}/chapters?language=en")
    chapters = []
    for ch in payload["chapters"]:
        chapters.append(
            {
                "id": ch["id"],
                "name_simple": ch["name_simple"],
                "name_arabic": ch["name_arabic"],
                "revelation_place": ch["revelation_place"],
                "verses_count": ch["verses_count"],
                "translated_name": ch.get("translated_name", {}).get("name", ""),
            }
        )
    out_path.write_text(json.dumps(chapters, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"[data] Saved {len(chapters)} chapters -> {out_path}")
    return chapters


def fetch_hilali_khan(chapters: List[dict], data_dir: Path) -> None:
    """Fetch Hilali & Khan (translation ID 203) for all 114 surahs cleanly."""
    data_dir.mkdir(parents=True, exist_ok=True)
    out_path = data_dir / "hilali_khan.json"
    if out_path.exists() and out_path.stat().st_size > 500_000:
        print(f"[data] {out_path} already exists, skipping.")
        return

    result: Dict[str, List[dict]] = {}
    bulk = http_get_json(f"{API_BASE}/quran/translations/203?fields=verse_key")
    translations = bulk.get("translations", [])
    if len(translations) >= 6236:
        idx = 0
        for ch in chapters:
            sid = ch["id"]
            count = ch["verses_count"]
            verses_for_ch = []
            for ayah_num in range(1, count + 1):
                item = translations[idx]
                idx += 1
                verses_for_ch.append(
                    {
                        "ayah": ayah_num,
                        "verse_key": item.get("verse_key", f"{sid}:{ayah_num}"),
                        "text": strip_footnotes(item["text"]),
                    }
                )
            result[str(sid)] = verses_for_ch
        print(f"[data] Bulk-fetched {idx} Hilali & Khan verses cleanly.")
    else:
        raise RuntimeError(f"Unexpected translation count: {len(translations)}")

    out_path.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")
    print(f"[data] Saved Hilali & Khan translation -> {out_path}")


def build_chapter_audio_and_timestamps(
    ffmpeg_bin: str,
    aac_args: List[str],
    reciter_id: int,
    surah_id: int,
    audio_out_dir: Path,
) -> Tuple[int, List[dict]]:
    out_m4a = audio_out_dir / f"{surah_id:03d}.m4a"
    resp = http_get_json(f"{API_BASE}/chapter_recitations/{reciter_id}/{surah_id}?segments=true")
    af = resp["audio_file"]
    audio_url = af["audio_url"]
    raw_timestamps = af.get("timestamps", [])

    timestamps: List[dict] = []
    for ts in raw_timestamps:
        ayah_num = int(ts["verse_key"].split(":")[1])
        timestamps.append(
            {
                "ayah": ayah_num,
                "start_ms": int(ts["timestamp_from"]),
                "end_ms": int(ts["timestamp_to"]),
            }
        )
    timestamps.sort(key=lambda x: x["ayah"])

    if not out_m4a.exists() or out_m4a.stat().st_size < 1_000:
        with tempfile.TemporaryDirectory() as tmpdir:
            mp3_path = Path(tmpdir) / f"{surah_id:03d}.mp3"
            mp3_path.write_bytes(http_get_bytes(audio_url))
            subprocess.run(
                [
                    ffmpeg_bin,
                    "-y",
                    "-loglevel",
                    "error",
                    "-i",
                    str(mp3_path),
                    *aac_args,
                    "-movflags",
                    "+faststart",
                    str(out_m4a),
                ],
                check=True,
            )

    size_kb = out_m4a.stat().st_size / 1024.0
    print(f"[audio] Surah {surah_id:03d}.m4a ({len(timestamps)} ayahs, {size_kb:.1f} KB)")
    return surah_id, timestamps


def main() -> None:
    parser = argparse.ArgumentParser(description="Prepare Notch Quran offline assets.")
    parser.add_argument(
        "--sample-only",
        action="store_true",
        help="Only download/encode audio for sample surahs (1, 18, 112-114) for fast dev testing.",
    )
    parser.add_argument(
        "--resources-dir",
        type=Path,
        default=Path("Resources"),
        help="Target Resources directory (default: Resources).",
    )
    args = parser.parse_args()

    res_dir: Path = args.resources_dir
    fonts_dir = res_dir / "Fonts"
    data_dir = res_dir / "Data"
    audio_dir = res_dir / "Audio" / "abu_bakr_shatri"
    audio_dir.mkdir(parents=True, exist_ok=True)

    ffmpeg_bin = find_ffmpeg()
    aac_args = detect_aac_encoder_args(ffmpeg_bin)
    print(f"[setup] Using ffmpeg: {ffmpeg_bin}")
    print(f"[setup] Using audio encoder args: {' '.join(aac_args)}")

    download_fonts(fonts_dir)
    chapters = fetch_chapters(data_dir)
    fetch_hilali_khan(chapters, data_dir)

    reciter_id = 4  # Abu Bakr al-Shatri (murattal) on Quran.com v4 chapter_recitations
    target_surahs = SAMPLE_SURAHS if args.sample_only else [ch["id"] for ch in chapters]

    timestamps_path = audio_dir / "timestamps.json"
    all_timestamps: Dict[str, List[dict]] = {}
    if timestamps_path.exists():
        try:
            all_timestamps = json.loads(timestamps_path.read_text(encoding="utf-8"))
        except Exception:
            all_timestamps = {}

    pending_surahs = [
        sid
        for sid in target_surahs
        if not ((audio_dir / f"{sid:03d}.m4a").exists() and str(sid) in all_timestamps and len(all_timestamps[str(sid)]) > 0)
    ]

    if pending_surahs:
        with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
            futures = {
                pool.submit(
                    build_chapter_audio_and_timestamps,
                    ffmpeg_bin,
                    aac_args,
                    reciter_id,
                    sid,
                    audio_dir,
                ): sid
                for sid in pending_surahs
            }
            for fut in concurrent.futures.as_completed(futures):
                sid, ts = fut.result()
                all_timestamps[str(sid)] = ts
                timestamps_path.write_text(
                    json.dumps(all_timestamps, ensure_ascii=False), encoding="utf-8"
                )
    else:
        print("[audio] All target surahs already prepared.")

    print(f"[done] Offline assets ready in {res_dir} (surahs prepared: {len(target_surahs)})")


if __name__ == "__main__":
    main()
