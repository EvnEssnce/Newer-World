# Where every sound comes from

Everything in this folder was made for this game by the scripts in `tools/audio/`.
Nothing here needs credit or limits what we do with it: the recordings used inside
are all CC0 (public domain), so the repository can hold and pass on the results.

| Folder | Made by | What is in it |
|---|---|---|
| `sfx/` | `make_sfx.py` | Synthesized in code; some layered with SFX Kit recordings |
| `ambience/` | `make_sfx.py` | Synthesized in code only |
| `music/`, `stings/`, `npc/` | `make_music.py` | Composed in code for this game, played by VSCO-2-CE and VCSL recordings and a plucked string synthesized in code |

Which SFX Kit recording each sound uses is in its function in `make_sfx.py`
(every `sfx("<name>")`).

## Recordings used

| Pack | Author | Licence | Downloaded from |
|---|---|---|---|
| SFX Kit 1.0.0 | Wyzowl | CC0-1.0 | npm `@fastmotion/sfx` 0.7.0, a copy of https://github.com/wyzowl/sfx-kit (commit 92780e7ab0cdfb557497a988089c47f46e8c7412) |
| VSCO 2 Community Edition | Versilian Studios (Sam Gossner) | CC0-1.0 | npm `@minicut/music-samples-1` and `-2` 1.0.0 |
| VCSL (claves, woodblock) | Versilian Studios (Sam Gossner) | CC0-1.0 | npm `@minicut/music-samples-1` 1.0.0 |

The packs themselves are not in the repository. `tools/audio/fetch_packs.sh`
downloads them into `build/audio_packs/`; then the two scripts make every file
again, the same each time.

**Adding a sound from somewhere else:** only files whose licence allows
redistribution (CC0, CC-BY with the credit written here). Add a row with the
author, the licence and the link.
