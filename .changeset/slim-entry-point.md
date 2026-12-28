---
"pam-duo-macos-updater": patch
---

Move the rest of the script into modules in `lib/`, leaving `bin/pam-duo-macos-updater` to read options, take the lock and clean up. Nothing it does changes, but an error zsh itself prints may name another function than before.
