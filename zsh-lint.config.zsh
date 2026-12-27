# How this repo's zsh is checked, by the installed @jjloneman/jj-kit-zsh-lint.
#
# - Its README lists every setting and rule. `*` in a glob crosses folders, and
#   a file in two classes counts as sourced before it counts as an entry point.

# Files someone, git or CI runs.
ENTRY_FILES=(.githooks/* bin/* libexec/* scripts/*.zsh test/*.test.zsh)

# Files other zsh sources, and the repo's own rules.
SOURCED_FILES=(
  lib/*
  scripts/coverage/*.zsh
  scripts/hooks/*.zsh
  scripts/lint/*.zsh
  test/*helpers.zsh
)

# Fixtures are deliberately wrong, so the tests check them one tree at a time.
IGNORED_FILES=(test/fixtures/*)

# The files root runs, which may source nothing.
ROOT_RUN_FILES=(libexec/*)

# The helper must stay one self-contained file, so it may run longer.
PER_FILE_LINE_LIMITS=(libexec/pam-duo-macos-updater-root 450)

# Rules only this repo has: how its records and its test files are shaped.
LOCAL_RULE_FILES=(scripts/lint/rules_records.zsh scripts/lint/rules_tests.zsh)

# Imported code that keeps its old style until its issue converts it. Never add
# new code here.
exempt bin/pam-duo-macos-updater \
  --except comment_width,helper_sources_nothing,zsh_syntax \
  --issue https://github.com/jjloneman/pam-duo-macos-updater/issues/3
exempt test/pam-duo-macos-updater.test.zsh \
  --except comment_width,helper_sources_nothing,zsh_syntax \
  --issue https://github.com/jjloneman/pam-duo-macos-updater/issues/4
