# Chatter Studio 1.10.2

Chatter Studio is a local text-to-speech application for Apple Silicon Macs. This release adds a safe upgrade from the older ChatterStudio data folder and preferences while keeping the original files. It includes manuscript import, voice library and cloning, cast narration, preview, WAV export and optional audio finishing.

Tested on one Mac mini M2 with 8 GB of memory: clean private runtime setup, model download, short default-voice generation, synthetic voice cloning and cast generation, GUI audition, import/rename/Trash, Save Recording and Stop. Long audiobook runs and other Mac models remain unverified. See [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md).

No user voices, recordings, model weights or Python runtime are bundled. Setup downloads dependencies and the model; Voice Explorer optionally contacts Kyutai. Use voices with permission and obtain consent for cloning.
