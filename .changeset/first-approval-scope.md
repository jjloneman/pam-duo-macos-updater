---
"pam-duo-macos-updater": patch
---

Correct what the script's header, the security policy and the helper's record say an approval protects. A changed helper still can't run until you install it, but an edited script could use an approval to run anything as root, and on macOS the command shown in a Duo push can be blank or false. Nothing the tool does changes.
