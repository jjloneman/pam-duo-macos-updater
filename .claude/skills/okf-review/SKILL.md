---
name: okf-review
description:
  "Summarize what changed in a repo's Open Knowledge Format (OKF) records since
  the person last signed each off, so they can decide what to verify. Use this
  skill when the person asks which records need review or sign-off, what changed
  in the records or decisions, or to walk them through the drafts before they
  run okf verify. It reads only, and never verifies."
---

<!-- Written by `okf init` from @jjloneman/okf-tools. Run it again to refresh this skill; to change it, copy it to a folder with another name, set `name` to that name, and delete this line. -->

# Review OKF records before sign-off

This skill reads a repo's OKF records and tells the person what changed in each
since they last signed it off, so they can decide what to verify. It writes
nothing, and it never verifies: signing off is the person's call, made with
`okf verify`.

Run every `okf` command through the repo's package manager, such as
`pnpm exec okf status`. `okf guide` prints every command and when you may run
each, from the installed version. Before you reason about an OKF field or what
it means, read its section of the spec with `okf spec --section <id>`, such as
`okf spec --section 7` for actors, and cite it.

## Find the records

1. Run `okf status --format json`, or name the records the person asked about.
   Each record's `group` says where it stands with the person's sign-off:
   - `changed`: signed off, then edited since, so the sign-off no longer holds;
   - `draft`: `status: draft`, and not edited since any sign-off it has;
   - `unverified`: never signed off;
   - `renew`: signed off and unchanged, but a file it cites changed since, which
     `changedSources` names; a `draft` whose `state` is `renew` has such a file
     too;
   - `stale`: signed off and unchanged, but past its `stale_after`;
   - `settled`: nothing to review.
2. Review the `changed`, `draft`, `unverified`, and `renew` records, and the
   `stale` ones when the person asks. For a `renew` record, read the changes to
   its `changedSources`, such as with `git log -p`, since `okf diff` shows no
   change to the record itself. Read the `skipped` list too: a file `okf status`
   can't read can't be signed off until it's fixed. When `renewalFailures` isn't
   empty, tell the person that a `settled` record may still need signing off
   again, and why.

## Read each one

1. Run `okf diff <record>`. It prints the diff since the person's last sign-off,
   or the whole record when there's none to diff from.
2. Read the record as it is now, and its sources where a claim depends on them.
3. Note, for the person:
   - **what it says**, in one line;
   - **what changed in meaning:** a decision added, reversed, or dropped, a fact
     or a number changed, a rejected option added; and, named apart, changes
     only of wording, links, or layout;
   - **what to check:** a claim with no source or footnote, a claim about code
     to check against that code (name the file), a date or version that can
     drift, and anything another record contradicts;
   - **for a stale record:** whether its sources still say what it does.

## Report

1. Open with a table: each record, its group, the size of its change (the lines
   `okf diff` shows changed, or "whole record" when it was never signed off),
   and your read of it: ready to sign off, needs a look, or needs fixing. Say
   that your read is a suggestion, and that the decision is theirs.
2. Then one short section per record, in the table's order, with the notes
   above.
3. End with how to sign off: `okf verify`, which asks in a terminal and shows
   the same diffs, or `okf verify --yes <record>...` for the ones they're ready
   to sign, which they can also ask you to run.

## Rules

- **Never edit a record while reviewing it.** When the person asks for a fix,
  make it as the okf-record skill says, and it's a draft again.
- **Never verify on your own judgment.** Run `okf verify --yes <record>...` only
  when the person asks you to, naming exactly the records they approved, and
  `--changed` only when they asked for every changed record.
- **Never add or change a `verified` entry by hand**, and never type a
  timestamp.
