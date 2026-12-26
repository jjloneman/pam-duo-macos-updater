---
name: okf-architecture
description:
  "Create, update, or audit an architecture record: an Open Knowledge Format
  (OKF) record of type Architecture that says how a codebase, or one part of it,
  is put together, written from the code it lists in sources. Use this skill
  when the person asks to document a repo's or a module's architecture, to bring
  an architecture record up to date after the code changed, or to check one
  against the code."
---

<!-- Written by `okf init` from @jjloneman/okf-tools. Run it again to refresh this skill; to change it, copy it to a folder with another name, set `name` to that name, and delete this line. -->

# Write an architecture record

An architecture record is an OKF record of `type: Architecture` that says how a
codebase, or one part of it, is put together, written only from the code it
lists in `sources`. This skill creates one, updates one after the code moves, or
audits one against the code. Follow the okf-record skill's rules throughout: the
record stays a draft, the CLI stamps it, and only the person signs it off, so
never add or change a `verified` entry.

Run every `okf` command through the repo's package manager, such as
`pnpm exec okf status`. `okf guide` prints every command and when you may run
each, from the installed version. Before you reason about an OKF field or what
it means, read its section of the spec with `okf spec --section <id>`, such as
`okf spec --section 7` for actors, and cite it.

Pick the mode from the person's request, and ask when it isn't clear:

- **create** a record that doesn't exist yet;
- **update** one whose code has changed, rewriting only what that change
  touched;
- **audit** one against the code, reporting and editing nothing.

## The record

- **`sources`** lists each file or folder the record was written from, as a
  block list of `id`, `resource`, and `title`. Write `resource` relative to the
  record's folder, such as `../../src/cli.ts`, and `id` in kebab-case, such as
  `cli`.
- **Every claim cites its source** with a footnote whose label is a source's
  `id`, such as `Every git call goes through one module.[^git]`, defined once at
  the end of the body as `[^git]: <the source's title>`. That's how an update
  finds the sections a change touched.
- **The body follows this outline**, leaving a section out only when it would be
  empty:

  ```md
  # <title>

  One to three paragraphs: what the code is, what it's for, and what this record
  covers.

  ## Components

  One bullet per module or folder: what it owns, and what it leaves to others.

  ## Data flow

  Numbered steps: how a request, a command, or a run moves through the
  components.

  ## Boundaries

  What calls in and what it calls out to: the public API, the file system, the
  network, other services.

  ## Invariants

  Rules the code keeps everywhere, such as which module alone does a kind of
  work.

  ## Decisions

  Links to the decision records that say why it's built this way.

  ## Caveats

  Known gaps, and what this record leaves out.
  ```

- **The opening paragraphs end with `Written from commit <sha>.`**, the short
  hash `git rev-parse --short HEAD` printed when you read the code. An update
  diffs the code from that commit, so set it again whenever you rewrite the
  record from newer code.
- **Write only what the code shows.** Leave intent the code doesn't show out, or
  name it as the person's, and never guess at code you didn't read.

## Create

1. Agree the scope with the person, the whole repo or one part of it, and where
   the record goes.
2. Read the code: the entry points first, then each module they reach. Keep a
   list of what you read; it becomes `sources`.
3. Run
   `okf new <record> --type Architecture --by <producer>/<version> --title "<title>" --description "<one sentence>" --tag <tag>...`,
   with one `--tag` per tag.
4. Add `sources` to the frontmatter, then write the body in the outline above,
   citing a source for every claim.
5. Run `okf index --check`, and tell the person the record is a draft for them
   to review and sign off.

## Update

1. Read the commit in the record's `Written from commit` line. Never use the
   last commit to touch the record, which a sign-off or a link fix moves on, or
   its `generated.at`, which a re-stamp moves on, without reading the code. When
   the line is missing, say so, and ask the person which commit to diff from.
2. Resolve each source's `resource` from the record's folder to a path from the
   repo root, then, from the repo root, list what changed in them since,
   committed or not: `git diff --stat <commit> -- <each path>`, and read the
   diffs. For a source that's a folder, look for files added to it since, too.
3. When nothing changed, say so and stop: an update with nothing to change
   writes nothing.
4. Find the sections whose footnotes cite a changed source, and rewrite only
   those, leaving every other section word for word. Add a source for new code
   the record should cover, and remove a deleted file's source with the claims
   that cite it.
5. Set the `Written from commit` line to the commit you read the code at, run
   `okf touch <record> --by <producer>/<version> --draft`, and `okf index` if
   the title or description changed. Then tell the person which sections
   changed, and why.

## Audit

1. Read the record, then each claim's cited source as it is now.
2. Give each claim one verdict:
   - **holds:** the code still does what it says;
   - **stale:** the code changed, and the claim no longer matches;
   - **wrong:** the code never did what it says;
   - **unsourced:** it cites no source;
   - **gone:** its source no longer exists.
3. List what the sourced code has that the record leaves out, such as a module
   in a sourced folder that no section names.
4. Report one table: the section, the claim in a few words, each source it
   cites, the verdict, and the evidence as `file:line`. Edit nothing and run no
   `okf touch`; offer an update for the stale, wrong, and gone rows.
