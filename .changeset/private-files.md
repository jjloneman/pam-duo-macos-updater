---
"pam-duo-macos-updater": patch
---

Document that other accounts on the Mac may be able to read the ntfy topic, from its file or from `ps` while an alert is sent, and how to make the file private. It also says why the state folder should be closed to other accounts under a loose umask. The decision record says how the tool will guard the topic and its own folders.
