# 🤝 Contributing

Thanks for your interest. This is one person's project that touches how `sudo`
works, so expect careful review, and please open an issue before starting
anything large.

## 📖 Table of contents

- [🧰 Setup](#-setup)
- [✅ Checks](#-checks)
- [🔀 Pull requests](#-pull-requests)
- [🧪 What tests can't prove](#-what-tests-cant-prove)
- [🔒 Security problems](#-security-problems)

## 🧰 Setup

You need macOS, because the tool targets its `/bin/zsh`, plus Node 26 and pnpm
for the repo's tooling, such as the formatter and Changesets.

```sh
pnpm install
```

This also turns on the git hooks in `.githooks/`, by setting this clone's
`core.hooksPath`, but only if it has none of its own. They run the zsh linter
this installs, so run it again when a hook asks.

- **Your global hooks stop running here,** because a repo's `core.hooksPath`
  overrides a global one. If you rely on one, such as a secret scanner, don't
  edit `.githooks/`, which is tracked and could be committed. Instead, point
  this clone's `core.hooksPath` at a folder of your own whose hooks run yours
  and then `.githooks/<hook>`. `pnpm install` leaves that setting alone.

## ✅ Checks

```sh
pnpm check
```

This checks that your zsh is a version this repo was tested on, formats, writes
the README's badges, checks the size of `AGENTS.md`, lints, tests, and checks
the records in `docs/`. CI runs the same checks.

- **If you change a record,** run `pnpm exec okf guide` first for the rules, and
  leave it a draft. Only the maintainer signs records off.

```sh
pnpm coverage
```

This runs the tests with a line tracer and prints each file's coverage. Lines
only a real run can reach go in `test/real-only.txt` with a reason, rather than
a faked test.

```sh
pnpm mutate
```

This breaks each line listed in `test/mutations.txt` in a scratch copy, one at a
time, and fails unless a test notices. Run it before you send a change to the
helper in `libexec/`, or to a listed line or its tests. It takes about half a
minute, and CI doesn't run it.

- **If `pnpm test` says a mutation can't be tried,** a listed line changed.
  Update its entry in that file, then run `pnpm mutate`.
- **If one survives,** add the test that would have noticed.

The code conventions and lint rules are in [AGENTS.md](AGENTS.md), with their
evidence in the [zsh scripting rules](docs/references/zsh-scripting-rules.md).
Three things that may surprise you:

- **The argument count is `${#}`.** The formatter corrupts the short form.
- **Most lint rules live in another repo,** in
  [jj-kit's zsh linter](https://github.com/jjloneman/jj-kit/tree/main/packages/zsh-lint#readme).
  A rule only this repo needs goes in `scripts/lint/`, with a bad tree and a
  good one under `test/fixtures/lint/`.
- **Tests read like vitest's:** `describe` and `test_case`, with `# Given -`,
  `# When -` and `# Then -` comments. See [AGENTS.md](AGENTS.md#-tests).

## 🔀 Pull requests

- **Titles** follow the [commit conventions](AGENTS.md#️-commit-conventions),
  because PRs are squash-merged.
- **Add a changeset** with `pnpm changeset`, for the changelog. CI fails without
  one.
- **Keep to one concern,** with tests alongside the change.
- **Never include keys, API hostnames or alert topics,** including in logs and
  examples.

## 🧪 What tests can't prove

Tests fake `sudo`, Duo and the compile. Real `sudo`, a real Duo push and a real
build are run only by the maintainer, on a real Mac, because a mistake there can
lock someone out of `sudo`.

- **Don't test against your own PAM setup** to try out a change unless you know
  how to recover from it.
- **Name anything only a real run can prove** in your PR, rather than writing a
  test that fakes it. Add it to `test/real-only.txt` too, which lists what's
  still left to a real run.
- **The maintainer's runs follow** the
  [real tests](docs/playbooks/real-tests.md) playbook, and its script,
  `scripts/real-tests.zsh`. Don't run either unless you can recover from a
  broken `sudo`.

## 🔒 Security problems

Please report these privately, as [SECURITY.md](SECURITY.md) describes, and not
in an issue or a PR.
