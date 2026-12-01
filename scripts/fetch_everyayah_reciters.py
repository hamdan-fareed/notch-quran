#!/usr/bin/env python3
"""
Download all 114 surahs from EveryAyah for:
- Maher al-Muaiqly -> Resources/Audio/maher_al_muaiqly/ (built-in)
- Yasser al-Dosari -> Resources/Audio/yasser_al_dosari/ (built-in)
- Nasser al-Qatami -> dist/Nasser-al-Qatami.zip (optional external pack ONLY)

Does NOT touch Abu Bakr al-Shatri.
For each surah, downloads per-ayah MP3s to a temp dir, decodes to 44.1 kHz mono WAV,
measures exact millisecond timestamps, merges gaplessly, encodes 32 kbps mono HE-AAC (.m4a)
with macOS `afconvert`, and immediately deletes all temp MP3/WAV files.
"""

import concurrent.futures
import json
import os
import shutil
import ssl
import subprocess
import tempfile
import threading
import time
import urllib.request
import wave
import zipfile
from pathlib import Path
from typing import Dict, List, Optional, Tuple


RECITERS = [
    {
        "id": "maher_al_muaiqly",
        "name": "Maher al-Muaiqly",
        "base_url": "https://everyayah.com/data/MaherAlMuaiqly128kbps/",
        "mode": "builtin",
    },
    {
        "id": "yasser_al_dosari",
        "name": "Yasser al-Dosari",
        "base_url": "https://everyayah.com/data/Yasser_Ad-Dussary_128kbps/",
        "mode": "builtin",
    },
    {
        "id": "nasser_al_qatami",
        "name": "Nasser al-Qatami",
        "base_url": "https://everyayah.com/data/Nasser_Alqatami_128kbps/",
        "mode": "zip_pack",
    },
]


def build_ssl_context() -> ssl.SSLContext:
    for cafile in (
        "/opt/homebrew/etc/ca-certificates/cert.pem",
        "/etc/ssl/cert.pem",
    ):
        if Path(cafile).is_file():
            return ssl.create_default_context(cafile=cafile)
    return ssl.create_default_context()


_SSL_CTX = build_ssl_context()


def find_ffmpeg() -> str:
    for candidate in (
        shutil.which("ffmpeg"),
        "/opt/homebrew/bin/ffmpeg",
        "/usr/local/bin/ffmpeg",
    ):
        if candidate and Path(candidate).is_file():
            return candidate
    raise RuntimeError("ffmpeg not found.")


def http_get_bytes(url: str, retries: int = 6) -> bytes:
    last_err: Optional[Exception] = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(
                url,
                headers={"User-Agent": "NotchQuran-AssetBuilder/1.0"},
            )
            with urllib.request.urlopen(req, timeout=45, context=_SSL_CTX) as resp:
                data = resp.read()
                if len(data) < 256:
                    raise RuntimeError(f"Empty audio payload ({len(data)} bytes) from {url}")
                return data
        except Exception as err:
            last_err = err
            time.sleep(0.6 * (attempt + 1))
    raise RuntimeError(f"Failed GET {url}: {last_err}")


def process_surah(
    ffmpeg_bin: str,
    base_url: str,
    surah_id: int,
    verses_count: int,
    audio_out_dir: Path,
) -> Tuple[int, List[dict]]:
    out_m4a = audio_out_dir / f"{surah_id:03d}.m4a"
    ayah_indices = list(range(1, verses_count + 1))

    with tempfile.TemporaryDirectory(prefix=f"nq_ea_{surah_id:03d}_") as tmpdir:
        tmp = Path(tmpdir)
        merged_wav = tmp / f"{surah_id:03d}_merged.wav"

        def fetch_and_decode(ayah_num: int) -> Tuple[int, Path, int]:
            filename = f"{surah_id:03d}{ayah_num:03d}.mp3"
            url = base_url.rstrip("/") + "/" + filename
            mp3_path = tmp / filename
            wav_path = tmp / f"{surah_id:03d}{ayah_num:03d}.wav"

            mp3_path.write_bytes(http_get_bytes(url))
            subprocess.run(
                [
                    ffmpeg_bin,
                    "-y",
                    "-loglevel",
                    "error",
                    "-err_detect",
                    "ignore_err",
                    "-i",
                    str(mp3_path),
                    "-vn",
                    "-sn",
                    "-dn",
                    "-ac",
                    "1",
                    "-ar",
                    "44100",
                    "-c:a",
                    "pcm_s16le",
                    str(wav_path),
                ],
                check=True,
            )
            # Delete temp MP3 immediately after decoding
            mp3_path.unlink(missing_ok=True)

            with wave.open(str(wav_path), "rb") as wf:
                frames = wf.getnframes()
                rate = wf.getframerate()
                duration_ms = int(round((frames / float(rate)) * 1000.0))
            return ayah_num, wav_path, duration_ms

        decoded: List[Tuple[int, Path, int]] = []
        with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ayah_pool:
            for item in ayah_pool.map(fetch_and_decode, ayah_indices):
                decoded.append(item)

        decoded.sort(key=lambda x: x[0])

        # Gapless sample-exact WAV merge in pure Python + cumulative millisecond timestamps
        timestamps: List[dict] = []
        cursor_ms = 0
        with wave.open(str(merged_wav), "wb") as out_wf:
            out_wf.setnchannels(1)
            out_wf.setsampwidth(2)
            out_wf.setframerate(44100)
            for ayah_num, wav_path, duration_ms in decoded:
                with wave.open(str(wav_path), "rb") as in_wf:
                    out_wf.writeframesraw(in_wf.readframes(in_wf.getnframes()))
                wav_path.unlink(missing_ok=True)
                start_ms = cursor_ms
                end_ms = cursor_ms + duration_ms
                timestamps.append(
                    {"ayah": ayah_num, "start_ms": start_ms, "end_ms": end_ms}
                )
                cursor_ms = end_ms

        # Encode merged WAV to 32 kbps mono HE-AAC (.m4a) via Apple afconvert
        tmp_m4a = tmp / f"{surah_id:03d}.m4a"
        subprocess.run(
            [
                "/usr/bin/afconvert",
                "-f",
                "m4af",
                "-d",
                "aach",
                "-b",
                "32000",
                "-c",
                "1",
                str(merged_wav),
                str(tmp_m4a),
            ],
            check=True,
        )
        shutil.move(str(tmp_m4a), str(out_m4a))

    size_kb = out_m4a.stat().st_size / 1024.0
    print(f"[{audio_out_dir.name}] Surah {surah_id:03d}.m4a ({len(timestamps)} ayahs, {size_kb:.1f} KB)", flush=True)
    return surah_id, timestamps


def build_reciter_all_114(
    ffmpeg_bin: str,
    chapters: List[dict],
    reciter: dict,
    audio_out_dir: Path,
    timestamps_path: Path,
) -> None:
    audio_out_dir.mkdir(parents=True, exist_ok=True)
    timestamps_path.parent.mkdir(parents=True, exist_ok=True)

    all_timestamps: Dict[str, List[dict]] = {}
    if timestamps_path.exists():
        try:
            all_timestamps = json.loads(timestamps_path.read_text(encoding="utf-8"))
        except Exception:
            all_timestamps = {}

    pending = [
        ch
        for ch in chapters
        if not (
            (audio_out_dir / f"{ch['id']:03d}.m4a").exists()
            and (audio_out_dir / f"{ch['id']:03d}.m4a").stat().st_size > 0
            and str(ch["id"]) in all_timestamps
            and len(all_timestamps[str(ch["id"])]) == ch["verses_count"]
        )
    ]

    print(f"==> Building {reciter['name']} ({len(pending)}/{len(chapters)} surahs pending)...", flush=True)
    if not pending:
        return

    ts_lock = threading.Lock()
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as surah_pool:
        futures = {
            surah_pool.submit(
                process_surah,
                ffmpeg_bin,
                reciter["base_url"],
                ch["id"],
                ch["verses_count"],
                audio_out_dir,
            ): ch["id"]
            for ch in pending
        }
        for fut in concurrent.futures.as_completed(futures):
            sid, ts = fut.result()
            with ts_lock:
                all_timestamps[str(sid)] = ts
                ordered_ts = {str(k): all_timestamps[str(k)] for k in sorted(int(x) for x in all_timestamps.keys())}
                timestamps_path.write_text(
                    json.dumps(ordered_ts, ensure_ascii=False),
                    encoding="utf-8",
                )


def package_zip_pack(pack_root: Path, zip_out: Path) -> None:
    zip_out.parent.mkdir(parents=True, exist_ok=True)
    tmp_zip = zip_out.with_suffix(".zip.tmp")
    if tmp_zip.exists():
        tmp_zip.unlink()

    with zipfile.ZipFile(tmp_zip, "w", compression=zipfile.ZIP_STORED) as zf:
        ts_file = pack_root / "timestamps.json"
        zf.write(ts_file, arcname="timestamps.json")
        audio_dir = pack_root / "audio"
        for m4a in sorted(audio_dir.glob("*.m4a")):
            zf.write(m4a, arcname=f"audio/{m4a.name}")

    shutil.move(str(tmp_zip), str(zip_out))
    size_mb = zip_out.stat().st_size / (1024.0 * 1024.0)
    print(f"[zip] Packaged optional pack -> {zip_out} ({size_mb:.1f} MB)", flush=True)


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    chapters_path = root / "Resources" / "Data" / "chapters.json"
    chapters: List[dict] = json.loads(chapters_path.read_text(encoding="utf-8"))
    ffmpeg_bin = find_ffmpeg()

    for rec in RECITERS:
        if rec["mode"] == "builtin":
            rec_dir = root / "Resources" / "Audio" / rec["id"]
            build_reciter_all_114(
                ffmpeg_bin=ffmpeg_bin,
                chapters=chapters,
                reciter=rec,
                audio_out_dir=rec_dir,
                timestamps_path=rec_dir / "timestamps.json",
            )
        else:
            pack_stage = root / "build" / f"{rec['id']}_pack"
            build_reciter_all_114(
                ffmpeg_bin=ffmpeg_bin,
                chapters=chapters,
                reciter=rec,
                audio_out_dir=pack_stage / "audio",
                timestamps_path=pack_stage / "timestamps.json",
            )
            package_zip_pack(pack_stage, root / "dist" / "Nasser-al-Qatami.zip")
            shutil.rmtree(pack_stage, ignore_errors=True)

    print("[done] All EveryAyah reciters completed cleanly.", flush=True)


if __name__ == "__main__":
    main()
