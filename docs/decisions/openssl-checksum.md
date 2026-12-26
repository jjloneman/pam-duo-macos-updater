---
type: Decision
title: "What confirms OpenSSL's download"
description:
  "An OpenSSL download will be built only when GitHub has locked its release or
  Homebrew's checksum matches, unless a person types a checksum for that build."
tags:
  - checksum
  - homebrew
  - immutable-release
  - integrity
  - openssl
  - signature
  - supply-chain
  - tampering
status: stable
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T08:34:14Z" }
verified: { by: "human:jjloneman", at: "2026-12-26T09:33:59Z" }
sources:
  - id: github-immutable
    resource: https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases
    title: GitHub - immutable releases
  - id: openssl-keys
    resource: https://openssl-library.org/source/pubkeys.asc
    title: OpenSSL - release signing keys
---

# What confirms OpenSSL's download

The tool compares OpenSSL's tarball with a checksum, but both come from the same
GitHub release. Someone who swapped the file there would swap the checksum too,
so something else has to confirm it.

## Decision

The owner chose both parts on 2026-12-25. Issue [#85] adds them. Until then, a
build goes ahead whether or not anything else confirms the file.

### What counts as confirmed

- **Either of two things is enough:**
  - GitHub has locked the release, which it reports as `immutable`;
  - Homebrew's record has the same version and the same checksum.
- **With neither, the tool refuses to build and sends an alert.** `status` and
  `check` won't offer that version either.
- **If Homebrew has the same version with another checksum, it always refuses,**
  as it does today.

Options that lost, with claims inferred on 2026-12-25 unless marked otherwise:

- **Rejected: build anyway, with a warning.** It never blocks a fix, but a
  swapped file would still be built after
  [its 7-day wait](release-moratorium.md). A warning seen on most builds stops
  being read.
- **Rejected for now: also require OpenSSL's signature.** It could catch a bad
  release from someone who broke into OpenSSL's GitHub account without getting
  the signing key. The 7-day wait is already there for a bad release, and this
  adds upkeep and risk. It can be added later without undoing this.
  - The current signing key lasts one year (Sourced 2026-12-25) [openssl-keys].
    3.5.1 and 3.5.9 are signed by different keys (Tested 2026-12-25). So builds
    could stop until the tool's copy is updated.
  - macOS has no `gpg` (Tested 2026-12-25), so the tool would need its own code
    to read signatures, where a mistake could let a bad file through.
- **Rejected: Homebrew's record alone.** It would have refused every 3.5 build
  for the year Homebrew was on 3.6.
- **Rejected: write each version's checksum into this repo by hand.** It would
  be copied from the same GitHub page, so it catches only a later swap, which a
  lock already prevents, and every fix would wait for a commit.
- **Rejected: more records like Homebrew's, such as FreeBSD's or Nixpkgs'.**
  Each picks its own series, as Homebrew did.

### Getting past a refusal

- **A person can type the checksum for one build.** They find it somewhere other
  than GitHub, and the download has to match it as well as GitHub's.
- **It won't get past Homebrew disagreeing,** since that's a sign of a swap, not
  a missing record.
- **`--ignore-moratorium` won't get past a refusal.** It's for a fix that can't
  wait, and a lock can be there on the first day.

Option that lost (Inferred 2026-12-25):

- **Rejected: no way past it.** `sudo` would keep the unfixed version until the
  tool was changed, and a rushed edit to the script is no safer than a typed
  checksum.

## Why

- **A lock stops the swap itself.** A locked release's files can't be changed or
  deleted, and its tag can't be used again, even if the release is deleted
  (Sourced 2026-12-25) [github-immutable].
- **OpenSSL has started locking releases.** 3.5.10 is the first in the 3.5
  series, and 4.0.4 and 4.1.1 were locked the same day (Tested 2026-12-25).
- **Homebrew's record is a second copy, not a second origin.** It points at the
  same GitHub file (Tested 2026-12-25), but it was written down when Homebrew
  took that version, so it shows a later swap (Inferred 2026-12-25).
- **Today's check can be off without a word.** With Homebrew on another version,
  failing or printing garbage, the script went ahead and printed nothing about
  it (Tested 2026-12-25).
- **It was off for a year.** Homebrew's `openssl@3` was on 3.6 from 2025-10-02
  to 2026-10-12, by the formula's history, so there was nothing to compare for
  any 3.5 release (Tested 2026-12-25).

## Consequences

- **A bad release from OpenSSL's own account isn't caught.** It would be locked,
  and Homebrew would copy it. Only the 7-day wait helps (Inferred 2026-12-25).
- **GitHub is trusted to report its own lock,** as it already is for the
  checksum.
- **Updates could stop, Duo's too.** Every build downloads both, so if OpenSSL
  stops locking releases while Homebrew is on another version, each build needs
  a typed checksum (Inferred 2026-12-25). Only one round of releases has been
  locked so far (Tested 2026-12-25).
- **A typed checksum is only as good as its source.** Nothing stops someone
  copying it from the same GitHub page (Inferred 2026-12-25).
- **This is only about OpenSSL.** Duo's checksum still comes from Duo alone, a
  gap accepted in
  [What the 7-day wait covers](release-moratorium.md#consequences).

## Not verified

- **Whether OpenSSL's signing key is kept apart from its GitHub account** isn't
  known, so a signature might not catch that break-in either.
- **Checking a signature with only macOS's tools** was tried in part. Its
  `openssl` decoded the signatures of 3.5.1, 3.5.9 and 3.5.10 with OpenSSL's
  published keys, but none was compared with a whole tarball (Tested
  2026-12-25).

[#85]: https://github.com/jjloneman/pam-duo-macos-updater/issues/85
