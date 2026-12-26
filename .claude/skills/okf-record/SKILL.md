---
name: okf-record
description:
  "Draft or edit an Open Knowledge Format (OKF) record in a repo that uses
  okf-tools, keeping its trust state honest: start it with okf new, re-stamp it
  with okf touch, leave it a draft, and never write verified. Use this skill
  whenever you create, rewrite, retitle, or retag a record, or audit sparse
  tags, in a bundle the okf config lists, alongside upstream's okf-generate
  skill for what to write."
---

<!-- Written by `okf init` from @jjloneman/okf-tools. Run it again to refresh this skill; to change it, copy it to a folder with another name, set `name` to that name, and delete this line. -->

# Draft an OKF record

This skill is the trust workflow okf-tools owns in this repo: who stamps a
record, when it's a draft, and who signs it off. For what goes in a record, such
as its sources, footnotes, type, links, and index lines, follow upstream's
[okf-generate](https://github.com/open-knowledge-format/open-knowledge-format/tree/527e81aff55992be21507e97004286789126f88c/skills/okf-generate)
skill for OKF v0.3, or the
[spec](https://github.com/open-knowledge-format/open-knowledge-format/blob/527e81aff55992be21507e97004286789126f88c/SPEC.md),
which `okf spec` prints, when it isn't installed. Where the two differ, this
skill wins in this repo.

Run every `okf` command through the repo's package manager, such as
`pnpm exec okf status`. `okf guide` prints every command and when you may run
each, from the installed version. Before you reason about an OKF field or what
it means, read its section of the spec with `okf spec --section <id>`, such as
`okf spec --section 7` for actors, and cite it.

## Rules

1. **Only `okf verify` signs a record off, and you never write `verified`.**
   Never add, change, or remove a `verified` entry, even when the person says
   the content is right. Signing a record off is the person's call, made with
   `okf verify`.
   - okf-generate differs here: it records a `human:<id>` verification once the
     person confirms the content. In this repo, tell them to run `okf verify`
     instead.
   - Run `okf verify --yes <record>...` only when the person asks you to verify,
     naming the records they approved; pass `--changed` instead only when they
     asked for every changed record. Never verify a record as a side effect of
     writing it.
2. **The CLI owns the clock.** Never type `generated.at`, or any other
   timestamp: a wrong time makes a record look changed, or signed off, when it
   isn't. `okf new` and `okf touch` take the time from the clock.
3. **A record you write or edit stays `status: draft`** until the person signs
   it off, unless you changed only its `tags`, the order of its `sources`, the
   order of its top-level keys, its `stale_after`, a path in one of its
   `sources` entries, in the `resource` and `title`, that follows its file's
   rename with no change but a module's layout and where its imports come from,
   one of its `sources` entries added, or repointed in the `resource` and
   `title`, that follows a split which only moved declarations, to the modules
   that took them, a GitHub permalink in the `resource` of one of its `sources`
   entries, re-pinned to another commit with nothing else in the entry changed,
   a trivial edit to it (formatting, whitespace, or link repair), or several of
   these, which keeps its status.
4. **Record yourself in `generated.by`** with `--by <producer>/<version>`, such
   as `--by claude-code/2.1.316`; never the person, whose actor `verifiedBy` in
   the okf config holds for signing off.

## Start a record

1. Read the bundle's `index.md` for the types and folders it already uses, and
   list its tags with `okf tags`.
2. Run
   `okf new <record> --type <type> --by <producer>/<version> --title "<title>" --description "<one sentence>" --tag <tag>...`.
   It writes the frontmatter as `status: draft`, with `generated` stamped from
   the clock, and syncs the `index.md` that lists it. It refuses a path anything
   is already at.
3. Write the body under an `# <title>` heading that repeats the frontmatter's
   `title`, and add any other frontmatter, such as `sources`, as okf-generate
   says. Write each `--tag` once per tag.
   - List in `sources` each repo file or folder the record was written from,
     with `resource` relative to the record's folder, such as
     `../../src/git.ts`, and footnote each claim it rests on with a footnote
     whose label is the source's `id`, such as `[^git]`. `okf check` then notes
     when a cited file changes after the record was written or signed off. Cite
     files, or a folder only when the record covers all of it, and leave out a
     file nearly every change touches, such as `package.json`, which would flag
     the record on every release.

## Edit a record

1. Run `okf status <record>` first, for a record that existed before this
   change. One with a `verified` entry describes something the person signed
   off, so tell them what you're changing and why.
2. Make the edit, keeping its `verified` history and the text you don't mean to
   change.
   - Add a `sources` entry for each repo file or folder the edit rests on,
     footnoted by its `id` on the claim it supports, and remove one the record
     no longer rests on, with its footnotes.
3. Run `okf touch <record>... --by <producer>/<version> --draft` after every
   edit, unless it changed only `tags`, the order of `sources`, the order of
   top-level keys, `stale_after`, a `sources` path, in its entry's `resource`
   and `title`, that follows its file's rename with no change but a module's
   layout and where its imports come from, a `sources` entry added, or repointed
   in its `resource` and `title`, that follows a split which only moved
   declarations, to the modules that took them, a GitHub permalink in a
   `sources` entry's `resource`, re-pinned to another commit with nothing else
   in the entry changed, a trivial edit (formatting, whitespace, or link
   repair), or several of these. It re-stamps `generated` from the clock and
   sets a `stable` record, or one with no `status`, back to `status: draft`,
   keeping its `verified` entry, so it shows as changed until it's signed off
   again.
4. When only a file a record cites changed, don't re-stamp it, since its text
   didn't change. Check it still holds against the file: if it does, leave it,
   and tell the person it needs signing off again, which `okf check` notes as
   `T007` and `okf verify` does; if it no longer does, edit it, as above.
5. After a change to a record's title, description, or tags, or a new or removed
   record, run `okf index` in the same change.
6. To rename or move a record, run `okf mv <record> <to>` instead of moving it
   by hand: it rewrites every link to it in the bundles and its index line,
   keeping every record's `generated` and `status`, since each is a link repair.
   Fix each link it lists from outside the bundles by hand. Add `--stub` when
   something outside the repo may link to the record: it leaves a short
   deprecated record at the old path that names the new one.

## Tags

- **Give each record 5 to 10 specific tags**, so a search finds it by any term a
  reader would type:
  - its topic, and the area of the repo it covers;
  - the tools and products it names;
  - the task or problem it's about;
  - the words someone searching for it would type, common synonyms included.
- **Reuse the bundle's tags first.** List them with `okf tags`, which reads
  every layout, rather than `grep`, and add a new tag only when none fits.
  - Prefer specific tags to broad ones: a tag most of the bundle's records carry
    helps no search.
  - Never add a near-duplicate of a tag the bundle has, such as its plural or
    another spelling.
- **Write `tags` as a block list**, one `- tag` per line, sorted, in kebab-case,
  even where upstream's examples show a one-line `[a, b]` list, which okf-tools
  reads as the same tags.
- **A change to `tags` alone keeps `generated` and `status`**, so a signed-off
  record stays signed off: don't run `okf touch` for it.
  - Any other change in the same edit, to the body or another field, `title` and
    `description` included, is re-stamped as usual, apart from a reorder of
    `sources` or of the top-level keys, or `stale_after`, or a `sources` path,
    in its entry's `resource` and `title`, that follows its file's rename with
    no change but a module's layout and where its imports come from, or a
    `sources` entry added, or repointed in its `resource` and `title`, that
    follows a split which only moved declarations, to the modules that took
    them, or a GitHub permalink in a `sources` entry's `resource`, re-pinned to
    another commit with nothing else in the entry changed, or a trivial edit
    (formatting, whitespace, or link repair).
  - Run `okf index` after it, which syncs each tag index.
- **Where `rules` in the okf config turns on a tag rule, it wins over these:**
  - `tags-count`'s `min` and `max` replace 5 to 10;
  - `tags-layout` with `flow` means a one-line `[a, b]` list;
  - `tags-vocabulary` allows only the tags it lists, so ask the person before
    adding one to it.

## Audit a bundle's tags

When the person asks you to audit a bundle's tags, or to fill out sparse ones:

1. Find the records to retag. When `rules` in the okf config turns `tags-count`
   on, run `okf check --format json` and take the `path` of each finding whose
   `rule` is `tags-count`. `okf check` exits 1 when any finding is an error, but
   still prints the report, so read it either way. Otherwise read each record's
   `tags`, in whichever layout it's written, and take each with fewer than 5 or
   more than 10.
2. Run `okf tags` for the bundle's vocabulary, then read each record you took.
3. Propose a list for each, by the rules above, in one table for the person: the
   record, its tags now, and the tags you propose, with each new tag marked.
   Write nothing yet.
   - Name each near-duplicate pair the bundle already has, such as `brew` and
     `homebrew`, so the person picks one name.
4. Write only the lists the person approves, in the layout the rules above give,
   changing nothing else in each record. Don't run `okf touch`: a change to
   `tags` alone keeps `generated` and `status`, so a signed-off record stays
   signed off.
5. Run `okf index`, which syncs each tag index, then `okf check`, and tell the
   person which records you retagged; `okf diff <record>` shows each one's
   change.

## Hand it over

Run `okf index --check`, then tell the person:

- each record you created or changed, all of them drafts awaiting their
  sign-off, apart from the ones in which you changed only `tags`, the order of
  `sources`, the order of top-level keys, `stale_after`, a `sources` path, in
  its entry's `resource` and `title`, that follows its file's rename with no
  change but a module's layout and where its imports come from, a `sources`
  entry added, or repointed in its `resource` and `title`, that follows a split
  which only moved declarations, to the modules that took them, a GitHub
  permalink in a `sources` entry's `resource`, re-pinned to another commit with
  nothing else in the entry changed, a trivial edit (formatting, whitespace, or
  link repair), or several of these, which keep their status;
- that `okf diff <record>` shows what changed since they last signed one off;
- that they sign records off with `okf verify`, or by asking you to.
