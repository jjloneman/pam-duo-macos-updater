---
"pam-duo-macos-updater": patch
---

Document where `failmode = secure` must sit in Duo's config: only `ikey`, `skey` and `host` may be set above it. Duo stops at the first line it can't read, so a typo above the line can let `sudo` through with no push and no password. The helper doesn't check this yet.
