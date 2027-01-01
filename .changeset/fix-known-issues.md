---
"pam-duo-macos-updater": patch
---

Fix six known issues. An install now refuses to start where Touch ID could pass the second approval in Duo's place, which is only before macOS 26. The daily check and an update wait for each other instead of overlapping. A build removes the folders that stopped ones left behind. An option a subcommand doesn't take is refused rather than ignored, and `--help` works. Releases are read past the first page when the installed one isn't on it. Duo's version is read from the name the module sends, so another library's can't be mistaken for it.
