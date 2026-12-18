# Chatter Studio 1.10.2 release checks — 17 December 2026

## Completed
- App launch and upgrade: the installed app opened outside the source tree and showed the migrated manuscript, selected voice and settings. Nine relevant legacy preference keys persisted under the new bundle ID. User files were copied without deleting originals.
- Existing automated regression suites: Word import 11, pronunciation 38, pause engine 33, project Swift 92 and quality 67 reported passing; the full scripts completed successfully.
- Speech: default voice produced a valid 2.92-second WAV using the installed runtime. A fresh scratch setup installed its own Python 3.12 runtime and packages, downloaded the model into an isolated cache and produced a valid 1.96-second WAV. A two-speaker cast request using a synthetic reference voice produced a valid 4.35-second WAV.
- Package inspection: no bundled voices, model, Git metadata or private identity-pattern matches. App-only dependencies and model licensing are documented in `THIRD_PARTY_NOTICES.md`.
- Existing Git history privacy audit: 15 commits have a nonapproved author email; the packaged source archive contains no `.git` history. The existing public repository history remains a concern for publishing source from that repository.

## Still to test before public release
- GUI Preview Selection, voice import, rename, trash and Save Recording buttons. Audition generation, Stop and Play/Pause state transitions were verified; listening quality was not assessed.
- Stop during a long generation; long-form narration and memory behaviour on the 8 GB target.
- Upgrade on a second account or clean Mac with copied test data; app first-launch UI and recovery after missing dependencies.
- Final source archive and GitHub release assets should be reviewed once more at publication time. Do not publish without the developer's explicit approval.

## Assessment
The earlier broad licensing concern is narrowed: the current app-only package bundles none of the downloaded model or Python packages, and the exact model and Kyutai donation directory have published licenses. The remaining public-release risk is primarily untested GUI/long-form behaviour and the privacy of existing Git history if that history is reused. A clean source snapshot can avoid including the old commits in a new package, but does not erase the old repository history.

## Final same-Mac checks
- GUI imported a synthetic WAV, renamed the voice, and moved it to Trash. Export produced a valid 24.4-second WAV; the test export was moved to scratch and the original narrator restored.
- Isolated 13-passage narration completed, saved 13 passage WAVs plus manifest and run records, and assembled a valid 213.8-second take. This is a multi-passage stress check, not a full audiobook-duration test.
- Fresh runtime setup and model download were tested on this Mac mini M2 with 8 GB; no second Mac is available.
