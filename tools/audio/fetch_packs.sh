#!/bin/sh
# Downloads the CC0 recordings the sound generators use into build/audio_packs
# (gitignored, ~90 MB). See assets/audio/SOURCES.md.
set -e
cd "$(dirname "$0")/../.."
fetch() {
	mkdir -p "build/audio_packs/$1"
	curl -fsSL "$2" -o "build/audio_packs/$1.tgz"
	tar -xzf "build/audio_packs/$1.tgz" -C "build/audio_packs/$1"
}
fetch sfx-kit https://registry.npmjs.org/@fastmotion/sfx/-/sfx-0.7.0.tgz
fetch strings-1 https://registry.npmjs.org/@minicut/music-samples-1/-/music-samples-1-1.0.0.tgz
fetch strings-2 https://registry.npmjs.org/@minicut/music-samples-2/-/music-samples-2-1.0.0.tgz
echo "Ready. Now: pip install numpy scipy soundfile; python3 tools/audio/make_sfx.py; python3 tools/audio/make_music.py"
