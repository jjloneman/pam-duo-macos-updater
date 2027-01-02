---
"pam-duo-macos-updater": patch
---

Keep the marker of an unfinished install across a restart, so an unproven module is still reported and the next install still restores the proven one. The marker is now beside the module rather than in `/var/run`, and both it and the kept module are written to disk before the swap. Run `pam-duo-macos-updater install-helper` to get this. If `/var/run/pam-duo-macos-updater-swapped` exists, an earlier install never finished, and that file is no longer looked at, so move it with `sudo mv /var/run/pam-duo-macos-updater-swapped /usr/local/lib/pam/pam_duo.so.swapped`. The next install then restores the proven module first.
