#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves a terminal is told apart from any other input.

typeset -gr LIB_DIR="${0:A:h:h}/lib"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/terminal.zsh"

# Runs shells on terminals of their own.
zmodload zsh/zpty

# Tests both kinds of input.
test_input() {
  local terminal_output=""

  # `zpty -r` sets this, and would otherwise create it with a warning.
  local REPLY=""

  describe "is_terminal_attached"
  test_case "fails when input isn't a terminal"

  # When - reading from a file
  call is_terminal_attached < /dev/null

  # Then - it says so
  expect_equal "status" "1" "${CALL_STATUS}"

  test_case "succeeds at a terminal"

  # When - asking in a shell on a terminal of its own
  zpty at_terminal "/bin/zsh -fc 'source \"\${1}\"
    is_terminal_attached
    print -r -- \"status \$?\"' at_terminal ${(q)LIB_DIR}/terminal.zsh"
  zpty -r at_terminal terminal_output "*status [0-9]*"
  zpty -d at_terminal

  # Then - it says so too
  expect_contains "output" "status 0" "${terminal_output}"

  return 0
}

run_module_tests "terminal" \
  test_input
exit "$?"
