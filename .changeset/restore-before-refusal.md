---
"pam-duo-macos-updater": patch
---

Restore the proven module before the helper refuses an install for anything it reads. If an earlier install never finished, a later one that the helper refused for another reason, such as a bad Duo config, used to leave the unproven module live. A refused install also no longer leaves its copy of the new module behind, and its message no longer says that nothing changed. Run `pam-duo-macos-updater install-helper` to get this, as installs are refused until you do.
