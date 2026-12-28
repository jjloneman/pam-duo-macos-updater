#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Fails when /bin/zsh is a version the zsh rules weren't tested on.
#
# - It's a test, not a lint rule, as pre-push lints each commit with that
#   commit's own rules. A macOS update would then block pushing older commits.
#
# - CI runs this file on its own first, so it must need nothing installed.

# Versions let through before they're tested, each with a comment naming the
# open issue for testing it.
typeset -gra PROVISIONAL_ZSH_VERSIONS=()

# The versions every Tested claim in the rules record was run on.
typeset -gra TESTED_ZSH_VERSIONS=(5.9)

# What a shell runs to print its version.
typeset -gr VERSION_SCRIPT='print -r -- "${ZSH_VERSION}"'

source "${0:A:h}/helpers.zsh"

# Prints what's wrong with a shell's version, or nothing if it's listed.
#
# - No versions at all is a problem to print, not a bad call. Refusing it
#   printed nothing, so emptying both lists let any zsh pass.
find_version_problem() {
  if ((${#} < 1)); then
    print -r -- "find_version_problem needs a shell, then any versions" >&2

    return 2
  fi

  local shell_path="${1}" shell_version
  local -a known_versions=("${@:2}")

  if ! shell_version="$("${shell_path}" -fc "${VERSION_SCRIPT}")"; then
    print -r -- "${shell_path} failed when asked for its version"

    return 0
  fi

  if [[ -z ${shell_version} ]]; then
    print -r -- "${shell_path} printed no version"

    return 0
  fi

  if ((${known_versions[(Ie)${shell_version}]} == 0)); then
    print -r -- "${shell_path} is zsh ${shell_version}, which this repo's zsh\
 rules weren't tested on. Listed: ${${(j:, :)known_versions}:-none}.
- To fix it, rerun what docs/references/zsh-scripting-rules.md marks Tested on\
 ${shell_version}, record the results there, then add ${shell_version} to\
 TESTED_ZSH_VERSIONS in test/zsh-version.test.zsh.
- If another fix can't wait for that, open an issue for it and add\
 ${shell_version} to PROVISIONAL_ZSH_VERSIONS there, with a comment naming the\
 issue."
  fi

  return 0
}

# Tests that this Mac's or runner's zsh is a listed version.
test_installed_zsh() {
  local version_problem

  describe "/bin/zsh"
  test_case "is a version the zsh rules were tested on"

  # When - checking it against both lists
  version_problem="$(find_version_problem /bin/zsh \
    "${TESTED_ZSH_VERSIONS[@]}" "${PROVISIONAL_ZSH_VERSIONS[@]}")"

  # Then - there is no problem, or the failure says what to do
  if [[ -n ${version_problem} ]]; then
    fail_check "version" "${version_problem}"
  fi

  return 0
}

# Tests that a shell that can't say its version is a problem.
test_unreadable_version() {
  describe "find_version_problem, unreadable version"
  test_case "fails a shell that can't say its version"

  # When/Then - one that fails, and one that prints nothing, are both problems
  expect_equal "failing" "/usr/bin/false failed when asked for its version" \
    "$(find_version_problem /usr/bin/false "${ZSH_VERSION}")"
  expect_equal "silent" "/usr/bin/true printed no version" \
    "$(find_version_problem /usr/bin/true "${ZSH_VERSION}")"

  return 0
}

# Tests that only a version on the list passes.
test_version_lists() {
  local installed_version="${ZSH_VERSION}"

  describe "find_version_problem, listed versions"
  test_case "passes a listed version"

  # When/Then - a list holding this zsh's version finds nothing
  expect_equal "problem" "" \
    "$(find_version_problem /bin/zsh 1.0 "${installed_version}")"

  test_case "says what to do about an unlisted version"

  # Given - versions that only resemble this zsh's
  local -a other_versions=("${installed_version}.1" "${installed_version%?}")
  local version_problem

  # When - checking this zsh against them
  version_problem="$(find_version_problem /bin/zsh "${other_versions[@]}")"

  # Then - it names both sides, the record and each list
  expect_contains "found" "is zsh ${installed_version}," "${version_problem}"
  expect_contains "listed" "Listed: ${(j:, :)other_versions}." \
    "${version_problem}"
  expect_contains "record" "docs/references/zsh-scripting-rules.md" \
    "${version_problem}"
  expect_contains "tested list" "TESTED_ZSH_VERSIONS" "${version_problem}"
  expect_contains "provisional list" "PROVISIONAL_ZSH_VERSIONS" \
    "${version_problem}"

  test_case "fails every version when none is listed"

  # When/Then - checking this zsh against nothing is a problem
  expect_contains "problem" "Listed: none." "$(find_version_problem /bin/zsh)"

  return 0
}

# Runs every test and reports the totals.
main() {
  test_version_lists
  test_unreadable_version
  test_installed_zsh
  finish_checks "zsh version"

  return "$?"
}

main "$@"
exit "$?"
