# Install Chatter Studio

1. Unzip the release package and move `Chatter Studio.app` to Applications. Keep any existing `ChatterStudio.app` until you have checked the new version.
2. Open the new app. If macOS asks whether to open the downloaded app, review its source and choose Open through the normal Finder workflow. The app is ad hoc signed, not notarized.
3. Press **Set Up Chatter Studio** if the speech engine is missing. Setup downloads a private Python 3.12 runtime and pinned speech packages. The first generation downloads the Chatterbox model. Allow several GB of free space and a network connection.
4. Try **Audition Voice** with **Default voice**, then a short manuscript passage. Check your imported voices and Saved folder before removing older app or data folders.

The app does not need Terminal for ordinary installation. Building from source requires Xcode command-line tools: run `./build-final.sh` from the source folder. On a Mac where setup fails, see [TROUBLESHOOTING.md](TROUBLESHOOTING.md).
