import json, sys
from mlx_audio.tts.generate import generate_audio
generate_audio(**json.load(sys.stdin))
