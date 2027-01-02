#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves, from the source alone, that the real-test script never calls sudo or
# launchctl, and that what it quotes from the tool and the helper is there.

typeset -gr REPO_ROOT="${0:A:h:h}"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"

# The root-owned helper, whose log lines the script reads.
typeset -gr HELPER_FILE="${REPO_ROOT}/libexec/pam-duo-macos-updater-root"

# The script's parts.
typeset -gr PARTS_DIR="${REPO_ROOT}/scripts/real-tests"

# A call to sudo or launchctl, in code that zsh has laid out itself.
#
# - That puts each command at the start of a line, or after one of the signs
#   here, with only these words before its name. A quoted string stays on the
#   line of the command it's for.
typeset -gr ROOT_CALL_PATTERN="(^|[|&;({!])[[:space:]]*\
((command|env|exec|if|nohup|until|while|!) )*([A-Za-z_]+=[^ ]* )*([^ ]*/)?\
(launchctl|sudo)( |$)"

# Prints the lines of some zsh code that call sudo or launchctl.
#
# - zsh parses the code as a function's body, and prints it back. None of it
#   runs.
find_root_calls() {
  local code_text="${1}"

  if ! eval "parsed_code() {"$'\n'"${code_text}"$'\n'"}"; then
    print -r -- "the code can't be parsed"

    return 0
  fi

  typeset -f parsed_code | grep -E "${ROOT_CALL_PATTERN}"
  unfunction parsed_code

  return 0
}

# Tests the lines the script looks for in the build log and in `status`.
test_quoted_text() {
  local helper_text quoted_line
  local -a quoted_lines

  describe "text the script quotes"
  test_case "is still what the helper and the tool print"

  # Given - what the script compares the build log's lines with
  helper_text="$(< "${HELPER_FILE}")"
  quoted_lines=(${(f)"$(sed -nE \
    -e 's/^typeset -gr EARLIER_INSTALL_LINE="(.*)"$/\1/p' \
    -e 's/^      "([^"$]+)"[^"]*\)$/\1/p' "${PARTS_DIR}/observations.zsh")"})

  # When - leaving out sudo's own line, which isn't in this repo
  quoted_lines=("${(@)quoted_lines:#sudo: a password is required}")

  # Then - the helper prints each of the four others
  expect_equal "lines found" 4 "${#quoted_lines}"

  for quoted_line in "${quoted_lines[@]}"; do
    expect_contains "helper" "-- \"${quoted_line}" "${helper_text}"
  done

  # And - `status` prints the warning
  quoted_line="$(sed -nE 's/^typeset -gr UNFINISHED_WARNING="(.*)"$/\1/p' \
    "${PARTS_DIR}/observations.zsh")"
  expect_contains "warning's start" "WARNING: " "${quoted_line}"
  expect_contains "status" "-- \"${quoted_line}" \
    "$(< "${REPO_ROOT}/lib/standing_problems.zsh")"

  return 0
}

# Tests the scan, then the script with it.
test_root_calls() {
  local code_file found sample

  describe "calls to sudo and launchctl"
  test_case "are found however they're written"

  # When/Then - each way of calling one is caught
  for sample in 'sudo -k' 'x="$(launchctl list)"' 'if ! sudo -v; then :; fi' \
    'A=b sudo -A true' '/usr/bin/sudo -v' 'true && exec sudo -v' \
    'print x | sudo tee y' 'f() { launchctl list; }'; do
    found="$(find_root_calls "${sample}")"
    expect_equal "${sample} found" 1 "$(print -r -- "${found}" | grep -c .)"
  done

  test_case "aren't in the script or its parts"

  # When/Then - no file has one, though many print how to
  for code_file in "${REPO_ROOT}/scripts/real-tests.zsh" \
    "${PARTS_DIR}"/*.zsh; do
    expect_equal "${code_file:t}" "" "$(find_root_calls "$(< "${code_file}")")"
  done

  return 0
}

# Tests reading the helper's limit, with the script's own command.
test_timeout_line() {
  local expression
  local -a limits

  describe "the helper's time limit"
  test_case "is found once, by the script's own expression"

  # Given - that expression
  expression="$(sed -nE "s/^    '(s\/.*CONFIRM_TIMEOUT_SECONDS.*)' .*/\1/p" \
    "${PARTS_DIR}/readiness.zsh")"
  expect_contains "expression" "CONFIRM_TIMEOUT_SECONDS" "${expression}"

  # When - reading the repo's helper with it
  limits=(${(f)"$(sed -nE "${expression}" "${HELPER_FILE}")"})

  # Then - there's one number
  expect_equal "limits found" 1 "${#limits}"
  expect_equal "what isn't a digit" "" "${limits[1]//[0-9]/}"

  return 0
}

run_module_tests "real-test source" \
  test_quoted_text \
  test_root_calls \
  test_timeout_line
exit "$?"
