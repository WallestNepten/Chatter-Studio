# Chatter Studio third-party notices

Chatter Studio's application package contains its native executable, its Python engine scripts and icon. It does **not** contain the Chatterbox model, a Python runtime, installed third-party Python packages, or voice recordings. First-launch setup downloads Python packages, and first generation downloads the selected model. Voice Explorer optionally downloads a selected preview or voice from Kyutai only after the user requests it.

The Chatter Studio application source is MIT licensed; see `LICENSE` in this package.

## Components downloaded during setup or first use

- [MLX Audio 0.6.11](https://github.com/Neywa-Labs/mlx-audio/blob/v0.6.11/LICENSE): MIT. Setup pins 0.6.11.
- [MLX](https://github.com/ml-explore/mlx/blob/main/LICENSE) and MLX Metal: MIT; setup pins 0.32.5.
- [Chatterbox 5-bit MLX model](https://huggingface.co/mlx-community/chatterbox-5bit): the model card labels it Apache-2.0 and identifies ResembleAI/chatterbox as the base model. [ResembleAI's base model](https://huggingface.co/ResembleAI/chatterbox) is labeled MIT. The model is downloaded to the user's cache; it is not in the app package.
- [Transformers](https://github.com/huggingface/transformers/blob/main/LICENSE): Apache-2.0; setup pins 5.27.1.
- [NumPy](https://numpy.org/doc/stable/license.html): BSD-3-Clause with additional notices for included components; setup pins 2.5.5.
- [imageio-ffmpeg](https://github.com/imageio/imageio-ffmpeg): BSD-2-Clause for its Python wrapper. Its downloaded wheel contains an FFmpeg binary with separate terms; consult the wheel's bundled license files before redistributing a runtime image. Setup pins 0.8.2.
- Setup resolves other Python dependencies at installation time. Their version-specific license files are installed with the runtime. Do not redistribute a copied runtime without auditing those exact wheels and their binary components.

## Optional Voice Explorer source

Voice Explorer browses only `_enhanced.wav` files under Kyutai's `voice-donations/` directory. [Kyutai's dataset README](https://huggingface.co/kyutai/tts-voices/raw/main/README.md) explicitly labels that directory CC0; other directories in the repository have different licenses, including noncommercial restrictions. Chatter Studio does not bundle these files. The user chooses which sample to import. Users should also have permission and consent for any personal recordings they clone.

## Distribution boundary

This notice documents the app-only package. If a future release bundles Python, model weights, or sample voices, the package and notices require a fresh license audit.
