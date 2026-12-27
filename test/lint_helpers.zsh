# Lint runs and scratch folders for the lint tests.
#
# - Sourced by `test/lint.test.zsh`, which sets LINT_COMMAND and REPO_ROOT
#   first.

typeset -g LINT_OUTPUT=""
typeset -gi LINT_STATUS=0
typeset -g PROBE_ROOT=""

# Lints a fixture tree on its own, with this repo's rules loaded.
#
# - Every script counts as sourced, so a fixture needs no shebang or header.
#   A glob for every file had the records' Markdown linted as zsh.
lint_tree() {
  if ((${#} != 1)); then
    print -r -- "lint_tree needs a tree" >&2

    return 2
  fi

  make_probe_root

  if ! cp -R -- "${1}/" "${PROBE_ROOT}"; then
    print -r -- "the lint tests need a copy of ${1}" >&2
    exit 1
  fi

  print -rl -- "SOURCED_FILES=(scripts/* test/*)" \
    "LOCAL_RULE_FILES=(scripts/lint/rules_{records,tests}.zsh)" \
    > "${PROBE_ROOT}/zsh-lint.config.zsh"
  run_lint --no-git --root "${PROBE_ROOT}"

  return 0
}

# Prints the rules that reported a file, sorted and joined by spaces.
list_reported_rules() {
  if ((${#} != 1)); then
    print -r -- "list_reported_rules needs a path" >&2

    return 2
  fi

  local finding
  local -aU rule_names=()

  for finding in ${(f)LINT_OUTPUT}; do
    if [[ ${finding} == "${1}:"* ]]; then
      rule_names+=("${${finding#*: }%%:*}")
    fi
  done

  # Sort first, because (o) and (j) together in quotes join without sorting.
  rule_names=("${(@o)rule_names}")
  print -r -- "${(j: :)rule_names}"

  return 0
}

# Replaces the scratch folder with one holding this repo's own rules.
#
# - The linter looks for a config's local rule files under the folder it checks.
#
# - A test case can't run without it, so a failure stops the whole file.
make_probe_root() {
  local probe_root

  remove_probe_root

  if ! probe_root="$(mktemp -d "${${TMPDIR:-/tmp}%/}/lint-test.XXXXXX")"; then
    print -r -- "the lint tests need a scratch folder" >&2
    exit 1
  fi

  typeset -g PROBE_ROOT="${probe_root}"

  if ! mkdir -- "${PROBE_ROOT}/scripts"; then
    print -r -- "the lint tests need a scripts folder" >&2
    exit 1
  fi

  if ! cp -R -- "${REPO_ROOT}/scripts/lint" "${PROBE_ROOT}/scripts"; then
    print -r -- "the lint tests need a copy of the rules" >&2
    exit 1
  fi

  return 0
}

# Removes the scratch folder, if there is one.
remove_probe_root() {
  if [[ -n ${PROBE_ROOT} ]]; then
    rm -rf -- "${PROBE_ROOT:?}"
  fi

  typeset -g PROBE_ROOT=""

  return 0
}

# Runs lint with the arguments given, and records its output and status.
run_lint() {
  local lint_output
  local -i lint_status

  lint_output="$("${LINT_COMMAND}" "$@" 2>&1)"
  lint_status="$?"
  typeset -g LINT_OUTPUT="${lint_output}"
  typeset -gi LINT_STATUS="${lint_status}"

  return 0
}

# Tests that every bad tree of a rule is scanned and caught.
#
# - Every tree stands alone, so an easy form can't hide a missed hard one.
test_bad_trees() {
  if ((${#} < 2)); then
    print -r -- "test_bad_trees needs a rule name and trees" >&2

    return 2
  fi

  local rule_name="${1}" tree_path

  shift

  for tree_path in "$@"; do
    test_case "catches ${tree_path:t}"

    # When - linting the tree on its own
    lint_tree "${tree_path}"

    # Then - lint finds the rule's problem
    expect_equal "status" "1" "${LINT_STATUS}"
    expect_contains "finding" ": ${rule_name}: " "${LINT_OUTPUT}"
  done

  return 0
}

# Tests that every good tree of a rule is scanned, and passes the rule.
#
# - A good tree can hold other findings, but must have been checked.
test_good_trees() {
  if ((${#} < 2)); then
    print -r -- "test_good_trees needs a rule name and trees" >&2

    return 2
  fi

  local rule_name="${1}" tree_path

  shift

  for tree_path in "$@"; do
    test_case "passes ${tree_path:t}"

    # When - linting the tree on its own
    lint_tree "${tree_path}"

    # Then - lint ran, and found nothing from the rule
    expect_equal "status is 0 or 1" "1" "$((LINT_STATUS <= 1))"
    expect_missing "finding" ": ${rule_name}: " "${LINT_OUTPUT}"
  done

  return 0
}
