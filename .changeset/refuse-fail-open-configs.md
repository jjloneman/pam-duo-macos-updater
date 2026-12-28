---
"pam-duo-macos-updater": patch
---

Refuse to install under a Duo config that Duo itself would fail open on, such as one with a typo above `failmode = secure`. Only `ikey`, `skey` and `host` may be set above that line, and no line may be indented or 199 bytes or longer. Run `pam-duo-macos-updater install-helper` to get this check.
