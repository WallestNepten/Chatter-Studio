![Chatter Studio](Retro%20Pixel%20Computer%20and%20Microphone.png)

# Chatter Studio

**HI-Slop Software** — Human intelligence. Artificial assistance. Questionable supervision.

Chatter Studio turns manuscripts into locally generated speech on Apple Silicon Macs. Import a Word document or enter text, choose a narrator, assign voices to dialogue, preview passages, and save WAV recordings. It uses Chatterbox through MLX Audio for speech generation and supports custom WAV voices with consent.

Version **1.10.2**, build **23**. The app is standalone; Vocal Storycraft is a separate project.

## Get started

See [INSTALL.md](INSTALL.md) for setup and [USER_GUIDE.md](USER_GUIDE.md) for the main controls. First use downloads a private Python runtime, speech packages and model. Generation runs locally after setup. Voice Explorer optionally accesses Kyutai's voice donation library when opened.

## Requirements and tested hardware

Requires an Apple Silicon Mac and macOS 15 or later, several GB of free space, and network access for first-time downloads. Tested on one Mac mini M2 with 8 GB of memory with the current macOS environment. The clean runtime and model download, short generation, cast/cloning request, and GUI audition/export were tested on that same machine. Other Mac models and long audiobook jobs have not been verified.

## Data and privacy

Voices, recordings, manuscripts and settings stay under `~/Library/Application Support/ChatterStudio` and the app's local preferences. The app copies eligible data from the older `~/ChatterStudio` folder on first launch without deleting the original. No account or telemetry is required. The distribution package contains no personal voices, manuscripts, generated audio, model or Python runtime. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and [LICENSE](LICENSE).
