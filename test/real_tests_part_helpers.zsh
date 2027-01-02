# What the tests of the parts in `scripts/real-tests/` share: every part, loaded
# once with stand-in settings.
#
# - Source test/helpers.zsh and test/module_helpers.zsh before this, and define
#   stand-ins after it, so a part can't replace one.
#
# - The parts fix their own paths while they load, so all of a file's tests use
#   one scratch folder, which is emptied before each of them.

# What the script loads for its parts: the time, a wait and a file's number.
zmodload zsh/datetime
zmodload zsh/zselect
zmodload -F zsh/stat b:zstat

# Text that would be private in a real run, planted where one could leak it.
typeset -gr PRIVATE_TEXT="/Users/canary on api-canary.duo.test"

# This repo, whose parts are under test.
typeset -gr REPO_ROOT="${0:A:h:h}"

# How long to wait for something in the background, in seconds.
typeset -gri WAIT_LIMIT_SECONDS=30

# Still the one in test/module_helpers.zsh, as this file's own comes later.
make_sandbox

# The scratch folder the parts' own paths are in.
typeset -gr PART_SANDBOX="${SANDBOX}"

# What the script itself sets for its parts.
typeset -gr REPO_DIR="${PART_SANDBOX}/repo"
typeset -gr SCRATCH_DIR="${PART_SANDBOX}/scratch"
typeset -gri SESSION_STARTED="${FAKE_NOW}"
typeset -gr TOOL_PATH="${PART_SANDBOX}/tool"

# Order: `record` comes first, as the others read its folder while they load.
for part_file in lib/{logging,reports} \
  scripts/real-tests/{record,cases,expectations,instructions,judging} \
  scripts/real-tests/{observations,questions,readiness,restart,running} \
  scripts/real-tests/watch; do
  if ! source "${REPO_ROOT}/${part_file}.zsh"; then
    print -r -u2 -- "couldn't load ${part_file}.zsh"

    exit 1
  fi
done

# Calls a function as `call` does, and checks that zsh had nothing to say of it.
call_part() {
  call "$@"
  expect_missing "${1}'s new globals" "created globally" "${CALL_OUTPUT}"
  expect_missing "${1}'s changed globals" "set in enclosing scope" \
    "${CALL_OUTPUT}"
  expect_missing "${1}'s unset names" "parameter not set" "${CALL_OUTPUT}"

  return 0
}

# Runs a function that may end the script in a shell of its own.
in_subshell() {
  ("$@")

  return "$?"
}

# Empties the scratch folder, and forgets what the last test left in the parts.
#
# - It replaces the one in test/module_helpers.zsh, which makes a new folder
#   that the parts' own paths wouldn't be in.
make_sandbox() {
  rm -rf -- "${PART_SANDBOX:?}"

  if ! mkdir -p -m 700 -- "${RECORDS_DIR}" "${PART_SANDBOX}/libexec" \
    "${PART_SANDBOX}/logs" "${SCRATCH_DIR}"; then
    print -r -- "the part tests need a scratch folder" >&2

    exit 1
  fi

  typeset -ga FAILING=()
  use_test_settings
  reset_parts

  return 0
}

# Puts a new file where the module goes, holding the text it's given.
replace_module() {
  print -r -- "${1}" > "${PAM_MODULE_PATH}.next"
  mv -f -- "${PAM_MODULE_PATH}.next" "${PAM_MODULE_PATH}"

  return "$?"
}

# Sets what the parts keep between calls back to how a run starts.
reset_parts() {
  typeset -g ANSWER="" CONFIRM_TIMEOUT=180 WATCHER_PID=""
  typeset -g BEFORE_CHECKSUM="" BEFORE_LOG="" BEFORE_NUMBER=""
  typeset -g RECORD_FILE="${SANDBOX}/record.md"
  typeset -g RESTART_BOOT="" RESTART_RECORD="" RESTART_VERDICT=""
  typeset -ga SWAP_NUMBERS=() SWAP_TIMES=()
  typeset -gA DETAILS=() OBSERVED=()

  return 0
}

# Waits until a command succeeds, and fails a check if it never does.
wait_until() {
  local -F deadline=$((EPOCHREALTIME + WAIT_LIMIT_SECONDS))

  while ((EPOCHREALTIME < deadline)); do
    if "$@"; then
      return 0
    fi

    zselect -t 2
  done

  fail_check "wait" "this never succeeded: $*"

  return 1
}
