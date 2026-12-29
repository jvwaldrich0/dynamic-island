#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Installs what "Speak to it" (Meta+Space) needs, for the current user: faster-whisper in its own Python
# environment at ~/.local/share/whisper/venv, and the large-v3-turbo model on the disk (about 1.6 GB),
# so the island can listen without the internet. Running it again only adds what's missing.
# usage: whisper.sh [--remove]
set -euo pipefail
venv=${XDG_DATA_HOME:-$HOME/.local/share}/whisper/venv
model=large-v3-turbo
# faster-whisper's engines come built for these; a newer Python can lack them for a while.
python=3.12

if [[ $EUID -eq 0 ]]; then
    echo "Run it as yourself, not as root: the voice lives in your home folder." >&2
    exit 1
fi

if [[ ${1:-} == --remove ]]; then
    rm -rf "$venv"
    rmdir "${venv%/venv}" 2> /dev/null || true
    echo "Removed. The model is still in the Hugging Face cache (~/.cache/huggingface/hub); delete models--*faster-whisper-$model there to free its space."
    exit
fi

command -v pw-record > /dev/null || echo "The island records with pw-record, from PipeWire: install pipewire for it to listen." >&2

if [[ ! -x $venv/bin/python ]]; then
    mkdir -p "${venv%/venv}"
    if command -v uv > /dev/null; then
        uv venv -q --python "$python" "$venv"
    else
        echo "uv isn't installed, so this uses $(python3 --version). If faster-whisper won't install, install uv and run this again." >&2
        python3 -m venv "$venv"
    fi
fi

if command -v uv > /dev/null; then
    VIRTUAL_ENV=$venv uv pip install -q --upgrade faster-whisper
else
    "$venv/bin/python" -m pip install -q --upgrade pip faster-whisper
fi

echo "Downloading the $model model, once (about 1.6 GB)…"
"$venv/bin/python" -c "from faster_whisper import download_model; download_model('$model')" > /dev/null
echo "Done. Press Meta+Space to speak; it needs \"Ask Claude from the search\" on, in Settings → Behaviour → Search."
