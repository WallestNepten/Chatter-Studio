# Troubleshooting

- **Set Up button appears:** Connect to the network, check that several GB are free, and retry. Setup installs only under the app's data folder. If it still fails, keep the error text and report it with the macOS version.
- **Missing model:** The first generation needs network access. Retry once connected; the model is cached for later local use.
- **Generation fails:** Try Default voice and a short passage. Check that a custom reference is a valid WAV. The Stop button cancels a stuck run without changing the manuscript.
- **Old voices missing:** Check `~/ChatterStudio/voices` and `~/Library/Application Support/ChatterStudio/voices`. The upgrade copies missing files and preserves both folders. Do not delete the old folder until the library is verified.
- **No sound:** Check the Mac's audio output and press Play on a completed take. Save a WAV and try it in another player.
- **Long jobs use too much memory or time:** Try shorter chapters. The model is loaded for each passage, which keeps peak memory lower but can slow long jobs.

For help, retain the precise status or error message. Avoid sending private manuscripts or voice recordings unless you choose to.
