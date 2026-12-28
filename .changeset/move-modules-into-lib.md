---
"pam-duo-macos-updater": patch
---

Move the script's support functions into modules in `lib/`, with no change to what it does. The script now needs that folder beside `bin/`, so link to it rather than copying the file. If a module is missing or broken, it says which and stops.
