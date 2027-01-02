---
"pam-duo-macos-updater": patch
---

Make `auto` and `status` report everything that needs a person, and return 1 for it. Both now count a daily check whose last run failed, an install that never finished, a helper that's missing or different, an installed release that's no longer listed, OpenSSL's series within 30 days of the end of its support, and a missing module on a Mac that was set up for Duo. An install that's still running is no longer called unfinished. Problems go to stderr, and what the Mac can tell alone comes before the release lookup.
