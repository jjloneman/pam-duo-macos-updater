#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves this repo's own lint rules and its linter config work.
#
# - The linter and its general rules are tested in their package.

typeset -gr REPO_ROOT="${0:A:h:h}"

# Order: these read REPO_ROOT, so they have to follow it.
typeset -gr FIXTURE_DIR="${REPO_ROOT}/test/fixtures/lint"
typeset -gr LINT_COMMAND="${REPO_ROOT}/node_modules/.bin/jj-kit-zsh-lint"

# The checkout itself, as coverage runs this from a traced copy with no .git.
typeset -gr SOURCE_ROOT="${COVERAGE_REPO_ROOT:-${REPO_ROOT}}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/lint_helpers.zsh"

# Tests that unconverted code is let off style rules, and nothing more.
#
# - The files root runs are widened to both, or helper_sources_nothing would
#   have nothing to say about either.
test_exemptions() {
  local exempt_file
  local long_comment="${(r:90::x:):-# }"

  describe "zsh-lint.config.zsh, exemptions"

  # Setup - bad files at both exempt paths, checked with this repo's config
  make_probe_root
  mkdir -- "${PROBE_ROOT}/bin" "${PROBE_ROOT}/test"
  cp -- "${REPO_ROOT}/zsh-lint.config.zsh" "${PROBE_ROOT}"
  print -r -- "ROOT_RUN_FILES=(bin/* test/*)" \
    >> "${PROBE_ROOT}/zsh-lint.config.zsh"

  for exempt_file in bin/pam-duo-macos-updater \
    test/pam-duo-macos-updater.test.zsh; do
    print -rl -- "${long_comment}" "source ./other" "echo hello" "if true" \
      > "${PROBE_ROOT}/${exempt_file}"
  done

  run_lint --no-git --root "${PROBE_ROOT}"

  for exempt_file in bin/pam-duo-macos-updater \
    test/pam-duo-macos-updater.test.zsh; do
    test_case "still checks ${exempt_file} for what matters"

    # When/Then - only the rules it isn't exempt from report it
    expect_equal "rules" "comment_width helper_sources_nothing zsh_syntax" \
      "$(list_reported_rules "${exempt_file}")"
  done

  return 0
}

# Tests that the linter and the formatter agree on which files are zsh.
#
# - A file only the formatter knows would never be linted, and one only the
#   linter knows would be formatted as bash.
test_formatter_agrees() {
  local formatted_files linted_files
  local -i list_status

  describe "zsh-lint.config.zsh and prettier.config.ts"
  test_case "name the same files as zsh"

  # When - listing the files each one treats as zsh
  linted_files="$("${LINT_COMMAND}" --root "${SOURCE_ROOT}" --list-files \
    | LC_ALL=C sort)"
  formatted_files="$(
    if ! cd -- "${SOURCE_ROOT}"; then
      exit 9
    fi

    git ls-files -z -co --exclude-standard \
      | /usr/bin/env PATH="${CALLER_PATH:-${PATH}}" \
        node "${REPO_ROOT}/test/list-zsh-files.mjs" | LC_ALL=C sort
  )"
  list_status="$?"

  # Then - the lists are the same, and not empty
  expect_equal "status" "0" "${list_status}"
  expect_contains "a known file" "scripts/test.zsh" "${linted_files}"
  expect_equal "files" "${linted_files}" "${formatted_files}"

  return 0
}

# Tests that the repo passes its own lint with no warnings.
test_repo_passes() {
  describe "zsh-lint.config.zsh, on this repo"
  test_case "finds nothing and exits 0"

  # When - linting the repo, or the untraced original under coverage
  run_lint --root "${SOURCE_ROOT}"

  # Then - there is no output, and the status is 0
  expect_equal "output" "" "${LINT_OUTPUT}"
  expect_equal "status" "0" "${LINT_STATUS}"

  return 0
}

# Tests one rule's bad and good fixtures.
test_rule_fixture() {
  if ((${#} != 1)); then
    print -r -- "test_rule_fixture needs a rule name" >&2

    return 2
  fi

  local -a bad_trees good_trees
  local rule_root="${FIXTURE_DIR}/${1}"

  describe "scripts/lint, rule ${1}"
  test_case "has a bad tree and a good tree"

  # When - listing the rule's fixture trees
  bad_trees=("${rule_root}"/bad*(/N))
  good_trees=("${rule_root}"/good*(/N))

  # Then - there is at least one of each
  if ((${#bad_trees} == 0 || ${#good_trees} == 0)); then
    fail_check "trees" "${rule_root}"

    return 0
  fi

  test_bad_trees "${1}" "${bad_trees[@]}"
  test_good_trees "${1}" "${good_trees[@]}"

  return 0
}

# Tests that this repo's rules and fixtures match, so no rule goes untested.
test_rules_have_fixtures() {
  local -a fixture_names rule_names

  describe "scripts/lint, rule list"
  test_case "has a fixture for every rule, and a rule for every fixture"

  # When - listing the rules marked as this repo's, and the fixture folders
  run_lint --root "${REPO_ROOT}" --list-rules
  rule_names=("${(@M)${(@f)LINT_OUTPUT}:#* \(local\)}")
  rule_names=("${(@)rule_names% \(local\)}")
  fixture_names=("${FIXTURE_DIR}"/*(/N:t))

  # Sort first, because (o) and (j) together in quotes join without sorting.
  rule_names=("${(@o)rule_names}")
  fixture_names=("${(@o)fixture_names}")

  # Then - the two lists are the same, and not empty
  expect_contains "a known rule" "test_shape" "${(j: :)rule_names}"
  expect_equal "names" "${(j: :)rule_names}" "${(j: :)fixture_names}"

  return 0
}

# Runs every test and reports the totals.
main() {
  local fixture_path

  test_rules_have_fixtures

  for fixture_path in "${FIXTURE_DIR}"/*(/N); do
    test_rule_fixture "${fixture_path:t}"
  done

  test_exemptions
  test_formatter_agrees
  test_repo_passes
  finish_checks "lint"

  return "$?"
}

# Removes the scratch folder however the run ends. zsh skips EXIT on a signal
# unless the signal's own trap exits.
trap remove_probe_root EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
main "$@"
exit "$?"
