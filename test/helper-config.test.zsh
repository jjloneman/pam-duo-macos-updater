#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves the root-owned helper refuses every Duo config that Duo would fail open
# on, and says what to change without printing a line of the file.
#
# - Duo's own parser gave each verdict below, at duo_unix 2.3.0 and 2.5.0.
#   docs/decisions/failmode-position.md says how, so check a new config the same
#   way rather than by reading the helper's patterns.
#
# - It loads a copy of the helper that runs nothing, with every path moved under
#   `/test`, so the real config can't be read.

typeset -gr HELPER_FILE="${0:A:h:h}/libexec/pam-duo-macos-updater-root"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"

# 99 accented letters of two bytes each, as printf escapes of 8 characters.
typeset -gr ACCENTS="${(l:792::\303\251:):-}"

# Text of 100 bytes, for building lines of an exact length.
typeset -gr HUNDRED="${(l:100::z:):-}"

# A comment of 198 bytes, the longest line allowed.
typeset -gr LONGEST="; ${HUNDRED}${HUNDRED[1,96]}"

# Stands for the secret key, which no message may show.
typeset -gr SECRET="hunter2"

# Configs that Duo reads as secure and the helper accepts, as printf formats.
#
# Order: these read LONGEST and SECRET, so they have to follow them.
typeset -grA ACCEPTED_CONFIGS=(
  "comments and blank lines" "; a\n# b\n\nfailmode = secure\n;c\n"
  "a line of 198 bytes" "${LONGEST}\nfailmode = secure\n"
  "a typo below" "failmode = secure\ntypo = 1\n"
  "a NUL byte after the value" "failmode = secure\0 ; x\n"
  "carriage returns" "[duo]\r\nikey = x\r\nfailmode = secure\r\n"
  "no final newline" "failmode = secure"
  "no spaces" "ikey=x\nfailmode=secure\n"
  "only spaces on a line" " \t\nfailmode = secure\n"
  "other settings below" "failmode = secure\nautopush = yes\n"
  "the usual layout"
  "[duo]\nikey = x\nskey = ${SECRET}\nhost = x\nfailmode = secure\n"
)

# Configs that at least one version of Duo fails open on.
typeset -grA FAIL_OPEN_CONFIGS=(
  "a continued value" "failmode = secure\n  safe\n"
  "a cut line of accented letters"
  "failmode = secure\n;${ACCENTS}failmode = safe\n"
  "a cut line that sets failmode"
  "failmode = secure\n${LONGEST}zfailmode = safe\n"
  "a cut line with a typo" "${LONGEST}z${SECRET}\nfailmode = secure\n"
  "a header with a comment inside" "[duo ;x]\nfailmode = secure\n"
  "a header with a NUL byte" "[duo\0]\nfailmode = secure\n"
  "a line with no =" "[duo]\n${SECRET}\nfailmode = secure\n"
  "a no-break space above" "\302\240\nfailmode = secure\n"
  "a no-break space after the value" "failmode = secure\302\240\n"
  "a no-break space in a name" "ikey\302\240= x\nfailmode = secure\n"
  "a second failmode" "failmode = secure\nfailmode = safe\n"
  "a second failmode after a tab" "failmode = secure\nfailmode\t= safe\n"
  "a setting Duo doesn't know" "typo = ${SECRET}\nfailmode = secure\n"
  "a value Duo refuses" "min_tls = 9\nfailmode = secure\n"
  "a vertical tab as an indent" "failmode = secure\n\vsafe\n"
  "an empty file" ""
  "an indented failmode in a section"
  "failmode = secure\n[other]\n  failmode = safe\n"
  "an unfinished header" "[duo\nfailmode = secure\n"
  "failmode = safe" "skey = ${SECRET}\nfailmode = safe\n"
  "ikey ;= x" "ikey ;= x\nfailmode = secure\n"
  "ikey in capitals" "IKEY = x\nfailmode = secure\n"
  "ikey with no =" "ikey\nfailmode = secure\n"
  "ikeys, which isn't ikey" "ikeys = x\nfailmode = secure\n"
  "no failmode" "[duo]\nikey = x\nskey = ${SECRET}\n"
  "text after the value" "failmode = secure # note\n"
)

# Configs Duo reads as secure, which the rule refuses to be safe.
typeset -grA STRICTER_CONFIGS=(
  "a comment after the value" "failmode = secure ; note\n"
  "a line of 199 bytes" "${LONGEST}z\nfailmode = secure\n"
  "an indented comment" "failmode = secure\n  ; note\n"
  "autopush above" "autopush = yes\nfailmode = secure\n"
)

# Stands in for grep, which runs, then fails if a test names its first option.
grep() {
  local -i grep_status

  command grep "$@"
  grep_status="$?"

  if ! succeeds "${1}"; then
    return 2
  fi

  return "${grep_status}"
}

# Loads the helper's functions and settings, with none read-only, so each test
# can point them at its own scratch folder.
#
# - The copy keeps the helper's file name and line numbers, which coverage uses.
prepare_helper_copy() {
  local helper_copy="${SANDBOX}/${HELPER_FILE:t}"

  sed -E \
    -e 's#^(typeset -g)r(i?) #\1\2 #' \
    -e 's#^(typeset -g [A-Z_]+=")/#\1/test/#' \
    -e 's#^(main "\$@"|exit \$\?)$##' \
    "${HELPER_FILE}" > "${helper_copy}"

  if command grep -nE '^(typeset -gr|main |exit )|"/(etc|usr|var)/' \
    "${helper_copy}" >&2; then
    print -r -- "the lines above weren't replaced, so nothing was run" >&2

    exit 1
  fi

  return 0
}

# Tests the configs the helper takes.
test_accepted() {
  local config_name

  describe "is_failmode_secure"
  test_case "accepts a config Duo reads as secure"

  for config_name in "${(@ko)ACCEPTED_CONFIGS}"; do
    # Given - one of them
    write_config "${ACCEPTED_CONFIGS[${config_name}]}"

    # When/Then - it's accepted, with nothing said
    call is_failmode_secure
    expect_equal "${config_name}" "0" "${CALL_STATUS}"
    expect_equal "${config_name}, output" "" "${CALL_OUTPUT}"
  done

  return 0
}

# Tests that a grep that fails is never read as finding nothing wrong.
test_failing_grep() {
  local first_option

  describe "is_failmode_secure, when grep fails"
  test_case "refuses, whichever grep it is"

  # Given - a config it would accept
  write_config "failmode = secure\n"

  for first_option in -a -aE -acE -aqE; do
    # When - one grep prints its result, then fails
    typeset -ga FAILING=("${first_option}")
    call is_failmode_secure

    # Then - it's refused
    expect_equal "${first_option}" "1" "${CALL_STATUS}"
  done

  test_case "refuses a config that isn't there"

  # Given - no config, and a grep that works
  typeset -ga FAILING=()
  rm -f -- "${DUO_CONFIG}"

  # When/Then - it's refused
  call is_failmode_secure
  expect_equal "status" "1" "${CALL_STATUS}"

  return 0
}

# Tests that the caller's locale can't change what counts as a space, or how
# long a line is.
test_locale() {
  local config_name space_count

  describe "is_failmode_secure, in a UTF-8 locale"
  test_case "still compares bytes"

  # Setup - this locale does make grep take a no-break space for a space
  space_count="$(printf 'x\302\240\n' \
    | LC_ALL=en_US.UTF-8 command grep -cE 'x[[:space:]]$')"
  expect_equal "spaces found" "1" "${space_count}"

  for config_name in "${(@ko)FAIL_OPEN_CONFIGS}"; do
    # Given - a config Duo fails open on, whose bytes this locale may regroup
    write_config "${FAIL_OPEN_CONFIGS[${config_name}]}"

    # When/Then - it's refused
    LC_ALL=en_US.UTF-8 call is_failmode_secure
    expect_equal "${config_name}" "1" "${CALL_STATUS}"
  done

  return 0
}

# Tests that each refusal says what to change.
test_reasons() {
  describe "is_failmode_secure, saying why"
  test_case "says which settings may stay above failmode"

  # Given - a line that's there, but too low
  write_config "autopush = yes\nfailmode = secure\n"

  # When/Then - it says what may be above it
  call is_failmode_secure
  expect_equal "output" "${DUO_CONFIG} must set failmode = secure, with only \
ikey, skey and host above it" "${CALL_OUTPUT}"

  test_case "says a line is indented or too long"

  # Given - an indented line
  write_config "failmode = secure\n  safe\n"

  # When/Then - it says what every line needs
  call is_failmode_secure
  expect_equal "output" "${DUO_CONFIG} needs unindented lines under 199 bytes" \
    "${CALL_OUTPUT}"

  test_case "says failmode is set twice"

  # Given - a second one
  write_config "failmode = secure\nfailmode = safe\n"

  # When/Then - it says to set it once
  call is_failmode_secure
  expect_equal "output" "${DUO_CONFIG} must set failmode exactly once" \
    "${CALL_OUTPUT}"

  return 0
}

# Tests the configs the helper refuses.
test_refused() {
  local config_name
  local -A refused_configs=(
    "${(@kv)FAIL_OPEN_CONFIGS}"
    "${(@kv)STRICTER_CONFIGS}"
  )

  describe "is_failmode_secure"
  test_case "refuses a config Duo could fail open on, and shows no line of it"

  for config_name in "${(@ko)refused_configs}"; do
    # Given - one of them
    write_config "${refused_configs[${config_name}]}"

    # When/Then - it's refused, saying why without the secret
    call is_failmode_secure
    expect_equal "${config_name}" "1" "${CALL_STATUS}"
    expect_contains "${config_name}, output" "${DUO_CONFIG} " "${CALL_OUTPUT}"
    expect_missing "${config_name}, secret" "${SECRET}" "${CALL_OUTPUT}"
  done

  return 0
}

# Points the helper at a scratch config holding the given printf format.
write_config() {
  if ((${#} != 1)); then
    print -r -- "write_config needs a printf format" >&2

    return 2
  fi

  typeset -g DUO_CONFIG="${SANDBOX}/pam_duo.conf"
  printf -- "${1}" > "${DUO_CONFIG}"

  return 0
}

make_sandbox
prepare_helper_copy

# The caller's grep options, which the helper must clear as it loads. With this
# one, it would take `IKEY` for `ikey`, where Duo stops.
typeset -gx GREP_OPTIONS="-i"
source "${SANDBOX}/${HELPER_FILE:t}"

run_module_tests "helper config" \
  test_accepted \
  test_failing_grep \
  test_locale \
  test_reasons \
  test_refused
exit "$?"
