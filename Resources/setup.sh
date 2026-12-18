#!/bin/bash
set -euo pipefail
base="$1"
mkdir -p "$base"
temp=$(mktemp -d "$base/bootstrap.XXXXXXXX")
trap 'rm -f "$temp/uv.whl" "$temp/uv"; rmdir "$temp"' EXIT
echo "Downloading setup tools…"
/usr/bin/curl -fLsS --proto '=https' --proto-redir '=https' --retry 2 --max-time 180 -o "$temp/uv.whl" 'https://files.pythonhosted.org/packages/11/e6/4aa347863e6dfd61e834e529ea8b0d16e357cc798ced8af406cc13cb1f35/uv-0.13.15-py3-none-macosx_11_0_arm64.whl'
echo "ad07db18d9b73584fdd080232756121175c8444f09a1c2198c5652f5ff28a796  $temp/uv.whl" | /usr/bin/shasum -a 256 -c - >/dev/null
/usr/bin/unzip -p "$temp/uv.whl" '*/scripts/uv' > "$temp/uv"
chmod 700 "$temp/uv"
export UV_PYTHON_INSTALL_DIR="$base/python" UV_CACHE_DIR="$base/cache" UV_NO_CONFIG=1 UV_SYSTEM_CERTS=true
echo "Installing private Python runtime…"
if [ ! -x "$base/runtime/bin/python" ]; then
 "$temp/uv" venv --managed-python --python 3.12 "$base/runtime"
fi
echo "Installing speech engine…"
"$temp/uv" pip install --python "$base/runtime/bin/python" --only-binary :all: 'mlx-audio==0.6.11' 'imageio-ffmpeg==0.8.2' 'mlx==0.32.5' 'transformers==5.27.1' 'numpy==2.5.5'
"$base/runtime/bin/python" -c 'import mlx_audio.tts.generate, imageio_ffmpeg, mlx_audio.tts.models.chatterbox'
touch "$base/installed-v1"
