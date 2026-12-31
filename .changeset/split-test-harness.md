---
"pam-duo-macos-updater": patch
---

Replace the imported test harness with tests of the root helper at every step, including each failure and signal it handles, and of the script and helper together. The test runner can now run only the files whose names match, and stops one that hangs. Nothing the tool runs changes.
