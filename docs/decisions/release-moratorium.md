---
type: Decision
title: "What the 7-day wait covers"
description:
  "A release will have to be 7 days old, and so will its tarball by its own
  server's date, so a file swapped on an old release waits too."
tags:
  - checksum
  - download
  - last-modified
  - moratorium
  - release
  - supply-chain
  - tarball
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T08:22:42Z" }
verified:
  - { by: "human:jjloneman", at: "2026-12-25T07:58:37Z" }
  - { by: "human:jjloneman", at: "2026-12-26T09:33:59Z" }
sources:
  - id: github-assets
    resource: https://docs.github.com/en/rest/releases/assets
    title: GitHub REST API - release assets
  - id: github-immutable
    resource: https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/establish-provenance-and-integrity/prevent-release-changes
    title: GitHub - preventing changes to your releases
  - id: github-releases
    resource: https://docs.github.com/en/rest/releases/releases
    title: GitHub REST API - releases
  - id: s3-metadata
    resource: https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingMetadata.html
    title: Amazon S3 - object metadata
---

# What the 7-day wait covers

New releases wait 7 days before this tool builds them, so a bad one has time to
be noticed and pulled. The wait only helps if it covers the file that gets
built, and today it covers only the version's entry on GitHub.

## Decision

The owner chose this on 2026-12-25.

- **The file must be 7 days old too,** as well as its release, by the
  `Last-Modified` date its own server sends with it. This is the same for
  OpenSSL and Duo.
- **Issue [#78] adds it.** Until then, the wait checks only GitHub's publish
  date.

What follows from it:

- **Every command uses the same rule.** `status`, `check` and `update` check
  both files a build would download, so none of them offers a build that would
  be refused. The date is checked again on the download that gets built.
- **A product that isn't being updated is checked too,** since every build
  downloads both tarballs. If its file changed under 7 days ago, the build is
  refused and names the product.
- **A file that's too new is held quietly,** and the next older release is
  considered.
- **A file changed more than a day after its release is reported as changed,**
  so a swap doesn't look like an ordinary wait.
- **A date or checksum that can't be read is an alert,** once the release is 7
  days old. That version isn't built, but fixes never stop arriving in silence.
- **"Ready" is sent only once both checksums are found** and both files are old
  enough.
- **`--ignore-moratorium` skips the file's date too,** since it exists for a fix
  that can't wait.

Options that lost:

- **Rejected: wait only on the version, as today, and say so.** A swapped file
  would get no wait.
- **Rejected: keep this Mac's own record of each checksum,** and build only what
  has stayed the same for 7 days. It trusts nobody's dates, but the wait would
  count from the first daily check. A new Mac, a lost record or a stopped daily
  job would delay every fix.
- **Rejected for now: the date check, plus a record that only alerts when a
  checksum changes.** It would catch a swapped file with a faked date. It can be
  added later without undoing this.
  - For OpenSSL, someone who could do that could also publish a new bad release
    and wait 7 days (Inferred 2026-12-25).
  - For Duo they couldn't, since its releases are listed on GitHub, so that gap
    is accepted. It takes changing the file and the checksum on `duo.com`, and
    faking the date (Inferred 2026-12-25).
- **Rejected: require GitHub's immutable releases.** No Duo release is one, and
  neither is any OpenSSL 3.5 release before 3.5.10. For OpenSSL, a lock is
  instead one of two things that can
  [confirm its download](openssl-checksum.md).
- **Rejected: compare the clock with the server's.** See the clock below.

## Why

- **A release's date says nothing about its file.** On GitHub, a file can be
  deleted and another uploaded under the same name [github-assets], and the
  documented way to edit a release has no field for its publish date
  [github-releases] (Sourced 2026-12-25).
- **For OpenSSL, the checksum doesn't catch a swap.** It's read from the same
  GitHub release as the file. Homebrew's copy can catch one, but only while
  Homebrew is on the same version (Sourced from the script, 2026-12-25).
- **For Duo, the date is about something else.** It comes from GitHub, while the
  file comes from `dl.duosecurity.com` and its checksum from `duo.com`. A swap
  there has to change both, or the checksum fails (Sourced from the script,
  2026-12-25).
- **Immutable releases don't cover it yet.** Of OpenSSL's 100 newest releases, 3
  are immutable, all from 2026-12-01, and none of Duo's 16 is (Tested
  2026-12-25). The setting applies only to releases made after it's turned on
  [github-immutable].
- **Both servers date their files,** and the dates fit (Tested 2026-12-25):
  - Duo's 8 newest files are dated within 16 minutes of their GitHub release, or
    the day before it.
  - The 4 OpenSSL files checked are dated within 3 minutes of their release, and
    within a second of the date GitHub's API gives the file.
  - The date arrives with the download itself, so it describes the bytes that
    get built.

## Consequences

- **The servers' dates are trusted.** Someone who controls a server, and not
  just its files, could state any date.
  - Duo's server answers as Amazon S3 (Tested 2026-12-25), where the uploader
    can't set the date [s3-metadata]. For a file uploaded in parts it's when the
    upload began, so an upload started a week early would look a week old
    (Inferred 2026-12-25).
  - Both servers sit behind caches that pass the date on, as their response
    headers show (Tested 2026-12-25). Amazon's rule doesn't cover those.
- **A re-upload blocks builds for up to 7 days,** even when the file is
  unchanged, as when a host moves its files. `--ignore-moratorium` is the way
  past it.
- **Duo's checksum isn't vouched for.** It comes from Duo alone, on a page whose
  only date is for the whole page (Tested 2026-12-25). OpenSSL's has its own
  record, [What confirms OpenSSL's download](openssl-checksum.md).
- **The clock is trusted.** A clock set far ahead makes everything old enough.
  Setting it takes root, as macOS's `settimeofday` manual says (Sourced
  2026-12-25), and root could change more than this.
- **The date's format must be checked before it's read.** macOS's `date` accepts
  extra text, the wrong weekday and 31 February, and refuses a valid date in a
  French locale (Tested 2026-12-25).

## Not verified

- **Nobody has seen a file swapped on either server.** The gap is read from the
  code and GitHub's docs. A test with a made-up release list showed that the
  script ignores the file's own date (Tested 2026-12-25).
- **Whether GitHub's file server lets an uploader set the date** wasn't checked.
- **Whether Duo or GitHub has ever re-uploaded unchanged files** isn't known,
  beyond the dates above.

[#78]: https://github.com/jjloneman/pam-duo-macos-updater/issues/78
