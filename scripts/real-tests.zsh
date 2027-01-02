#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Walks the owner through the real tests, checks each result, and records it.
#
# - docs/playbooks/real-tests.md says what to do first, and which of its steps
#   this takes over. Only a person can run it: it needs real Duo pushes.
#
# - It never runs sudo or launchctl itself. The tool it runs asks sudo for what
#   an install needs, and it tells the person what to type for the rest.
#
# - It stops at the first result that doesn't match, since a later case would
#   start from an unknown state.
#
# - Each run writes one record in the `real-tests` folder beside the tool's own
#   state. It holds only numbers, versions, and words from a fixed set, so none
#   of it can be a name, a host or a key.
#
# - It exits 0 when every case it ran matched, 1 when one didn't or it refused
#   to start, and 2 when called wrongly.

# Read the time without starting a program.
zmodload zsh/datetime

# Hold a lock for as long as this process lives.
zmodload zsh/system

# Wait without starting a program, which Ctrl+C would stop.
zmodload zsh/zselect

# Read a file's number without starting a program.
zmodload -F zsh/stat b:zstat

# The repo this script is in, found from its own real path.
typeset -gr REPO_DIR="${0:A:h:h}"

# Load the parts of the tool this needs, then this script's own.
#
# - `durations` comes before `paths`, which calls to_seconds while it loads.
#
# - A sourced file can stop partway while its caller carries on, so check each.
#
# - `record` is the first part, as the others read its folder while they load.
for part in lib/{durations,helper,logging,pam_module,paths,reports,terminal} \
  scripts/real-tests/{record,cases,expectations,instructions,judging} \
  scripts/real-tests/{observations,questions,readiness,restart,running} \
  scripts/real-tests/watch; do
  if ! source "${REPO_DIR}/${part}.zsh"; then
    print -r -u2 -- "real-tests: couldn't load ${part}.zsh"
    exit 1
  fi
done

# How long to wait for another copy's lock, which is long enough for one that's
# just ending.
typeset -gri LOCK_WAIT_SECONDS=1

# When this run started, which is what an earlier sudo approval is timed from.
typeset -gri SESSION_STARTED="${EPOCHSECONDS}"

# The tool under test.
typeset -gr TOOL_PATH="${REPO_DIR}/bin/pam-duo-macos-updater"

# The scratch folder, which holds what the tool printed.
typeset -g SCRATCH_DIR=""

# Succeeds if every argument is a case, or `after-restart` is the only one.
are_cases_known() {
  local argument

  if [[ ${1:-} == after-restart && ${#} == 1 ]]; then
    return 0
  fi

  for argument in "$@"; do
    if ((${CASE_NAMES[(Ie)${argument}]} == 0)); then
      print -r -u2 -- "real-tests: unknown case: ${(V)argument}"

      return 1
    fi
  done

  return 0
}

# Stops the watcher and removes the scratch folder, however the run ends.
#
# - It leaves an unfinished restart's notes alone, as a restart ends this script
#   with a signal too.
clean_up() {
  stop_watcher

  if [[ -n ${SCRATCH_DIR} ]]; then
    rm -rf -- "${SCRATCH_DIR:?}"
  fi

  typeset -g SCRATCH_DIR=""

  return 0
}

# Makes the records folder, takes its lock, and makes the scratch folder.
#
# - The lock keeps two copies from watching one module. It ends with this
#   process, and nothing else may open the file while it's held.
make_folders() {
  local lock_file="${RECORDS_DIR}/lock" lock_descriptor scratch_dir

  if ! mkdir -p -- "${RECORDS_DIR}"; then
    fail "couldn't make ${RECORDS_DIR}"

    return 1
  fi

  if ! chmod 700 "${RECORDS_DIR}"; then
    fail "couldn't make ${RECORDS_DIR} private"

    return 1
  fi

  if ! : >> "${lock_file}"; then
    fail "couldn't write to ${RECORDS_DIR}"

    return 1
  fi

  if ! zsystem flock -t "${LOCK_WAIT_SECONDS}" -f lock_descriptor \
    "${lock_file}" 2> /dev/null; then
    fail "another copy of this script is running"

    return 1
  fi

  if ! scratch_dir="$(mktemp -d "${${TMPDIR:-/tmp}%/}/real-tests.XXXXXX")"; then
    fail "couldn't make a scratch folder"

    return 1
  fi

  typeset -g SCRATCH_DIR="${scratch_dir}"

  return 0
}

# Prints how to run this script, and each case.
print_usage() {
  local case_name

  print -r -- "Usage: scripts/real-tests.zsh [<case>...]"
  print -r -- "       scripts/real-tests.zsh after-restart"
  print -r -- ""
  print -r -- "With no case it offers each in turn. The cases are:"

  for case_name in "${CASE_NAMES[@]}" after-restart; do
    print -r -- "  ${(r:18:)case_name} ${CASE_SUMMARIES[${case_name}]}"
  done

  return 0
}

# Checks the arguments, gets ready, and runs the cases asked for.
main() {
  if [[ ${1:-} == (-h|--help) ]]; then
    print_usage

    return 0
  fi

  if ! are_cases_known "$@"; then
    print_usage >&2

    return 2
  fi

  # Every question needs a person, so look before touching anything.
  if ! is_terminal_attached; then
    fail "the real tests need a person at a terminal"

    return 1
  fi

  if ! make_folders; then
    return 1
  fi

  if [[ ${1:-} == after-restart ]]; then
    finish_restart

    return "$?"
  fi

  run_cases "$@"

  return "$?"
}

# Clean up however this ends. zsh skips EXIT on a signal unless the signal's
# own trap exits.
trap 'clean_up' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

main "$@"
exit "$?"
