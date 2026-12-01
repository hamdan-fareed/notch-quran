#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_ROOT="$ROOT_DIR/build"
VENV_DIR="$BUILD_ROOT/.munajjam-venv"
MUNAJJAM_SRC="$BUILD_ROOT/Munajjam-src"
MODEL_STAGE="$BUILD_ROOT/whisper-base-ar-quran-ct2"
ENGINE_OUT="$BUILD_ROOT/MunajjamEngine"
PYINSTALLER_WORK="$BUILD_ROOT/pyinstaller-work"

mkdir -p "$BUILD_ROOT"

echo "==> [1/5] Setting up Python build venv..."
if [ ! -d "$VENV_DIR" ]; then
    python3 -m venv "$VENV_DIR"
fi
"$VENV_DIR/bin/pip" install --upgrade pip >/dev/null

echo "==> [2/5] Fetching Munajjam source and installing runtime + build dependencies..."
if [ ! -d "$MUNAJJAM_SRC/munajjam" ]; then
    rm -rf "$MUNAJJAM_SRC"
    git clone --depth 1 https://github.com/Itqan-community/Munajjam.git "$MUNAJJAM_SRC"
fi

# Install Munajjam without forcing heavy optional transformers/sherpa-onnx if unused at runtime,
# then install exact runtime deps + faster-whisper + pyinstaller + imageio-ffmpeg + ctranslate2 converter deps.
"$VENV_DIR/bin/pip" install --no-deps -e "$MUNAJJAM_SRC/munajjam" >/dev/null
"$VENV_DIR/bin/pip" install \
    "pydantic>=2.0.0" \
    "pydantic-settings>=2.0.0" \
    "numpy>=1.24.0,<2.0.0" \
    "scipy>=1.10.0" \
    "librosa>=0.10.0" \
    "pydub>=0.25.1" \
    "rapidfuzz>=3.0.0" \
    "soundfile>=0.12.0" \
    "faster-whisper>=1.0.0" \
    "ctranslate2>=4.0.0" \
    "huggingface_hub>=0.20.0" \
    "pyinstaller>=6.0.0" \
    "imageio-ffmpeg>=0.5.0" >/dev/null

echo "==> [3/5] Preparing offline CTranslate2 Quran Whisper model (tarteel-ai/whisper-base-ar-quran)..."
if [ ! -f "$MODEL_STAGE/model.bin" ]; then
    rm -rf "$MODEL_STAGE"
    # Use ctranslate2 + transformers in a clean conversion step or download pre-converted tarteel-ai CTranslate2 weights
    # First check if transformers + torch are installed for ct2-transformers-converter; install temporarily if needed
    if ! "$VENV_DIR/bin/python" -c "import transformers, torch" 2>/dev/null; then
        "$VENV_DIR/bin/pip" install "transformers>=4.36.0" "torch>=2.1.0" >/dev/null
    fi
    "$VENV_DIR/bin/ct2-transformers-converter" \
        --model "tarteel-ai/whisper-base-ar-quran" \
        --output_dir "$MODEL_STAGE" \
        --quantization int8 \
        --copy_files preprocessor_config.json tokenizer_config.json special_tokens_map.json added_tokens.json normalizer.json vocab.json merges.txt \
        || "$VENV_DIR/bin/python" -c "
from huggingface_hub import snapshot_download
snapshot_download('OdyAsh/faster-whisper-base-ar-quran', local_dir='$MODEL_STAGE')
"
fi

# Ensure fast tokenizer.json exists in MODEL_STAGE so faster-whisper runs 100% offline
if [ ! -f "$MODEL_STAGE/tokenizer.json" ]; then
    echo "==> Generating offline tokenizer.json for faster-whisper..."
    "$VENV_DIR/bin/python" -c "
from transformers import WhisperTokenizerFast
tok = WhisperTokenizerFast.from_pretrained('tarteel-ai/whisper-base-ar-quran')
tok.save_pretrained('$MODEL_STAGE')
"
fi

echo "==> [4/5] Freezing munajjam-cli via PyInstaller (onedir, stripped bloat)..."
rm -rf "$PYINSTALLER_WORK" "$ENGINE_OUT"
mkdir -p "$PYINSTALLER_WORK" "$ENGINE_OUT"

"$VENV_DIR/bin/pyinstaller" \
    --noconfirm \
    --clean \
    --onedir \
    --name "munajjam-cli" \
    --distpath "$PYINSTALLER_WORK/dist" \
    --workpath "$PYINSTALLER_WORK/build" \
    --specpath "$PYINSTALLER_WORK" \
    --collect-data munajjam \
    --collect-data faster_whisper \
    --collect-all ctranslate2 \
    --exclude-module torch \
    --exclude-module torchvision \
    --exclude-module torchaudio \
    --exclude-module transformers \
    --exclude-module sherpa_onnx \
    --exclude-module matplotlib \
    --exclude-module tkinter \
    --exclude-module PyQt5 \
    --exclude-module PySide6 \
    --exclude-module IPython \
    --exclude-module pandas \
    --exclude-module onnxruntime \
    --exclude-module sklearn \
    --exclude-module hf_xet \
    "$ROOT_DIR/scripts/munajjam_cli_entry.py"

cp -R "$PYINSTALLER_WORK/dist/munajjam-cli/"* "$ENGINE_OUT/"

echo "==> [5/5] Copying offline model weights & static macOS ffmpeg binary..."
mkdir -p "$ENGINE_OUT/models"
cp -R "$MODEL_STAGE/"* "$ENGINE_OUT/models/"

FFMPEG_STATIC="$("$VENV_DIR/bin/python" -c 'import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())')"
cp "$FFMPEG_STATIC" "$ENGINE_OUT/ffmpeg"
chmod +x "$ENGINE_OUT/ffmpeg"
chmod +x "$ENGINE_OUT/munajjam-cli"

echo "==> Built standalone MunajjamEngine at $ENGINE_OUT"
du -sh "$ENGINE_OUT"
