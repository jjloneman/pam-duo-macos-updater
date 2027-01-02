# Stand-ins for the tools the root-owned helper runs, which can fail, stay
# silent or send a signal at a chosen call.
#
# - Source this after test/module_helpers.zsh, then call make_stand_in_tools
#   once in each sandbox, and set_faults in each test case.
#
# - Each one refuses a path outside the sandbox, then does what `set_faults`
#   says, or runs the real tool.
#
# - Each acts while the helper waits for it, so no test has to guess when to
#   send a signal or an approval.

# How long a stand-in waits for the test to answer, in tenths of a second.
typeset -gri ANSWER_TIMEOUT_TENTHS=300

# The helper's tools that a stand-in plays.
typeset -gra PLAYED_TOOLS=(cp install mv rm shasum sleep stat sync touch)

# Writes a stand-in for each of the helper's tools.
#
# - Each is these functions, run with the name it was called by.
make_stand_in_tools() {
  local played_tool stand_in_text

  stand_in_text="$(
    print -r -- '#!/bin/zsh -f'
    print -r -- 'emulate -R zsh'
    print -r -- 'setopt no_unset pipe_fail warn_create_global warn_nested_var'
    print -r -- 'path=(/usr/bin /bin /usr/sbin /sbin)'
    print -r -- 'typeset -gr SANDBOX="${0:A:h:h}"'
    print -r -- "typeset -gri ANSWER_TIMEOUT_TENTHS=${ANSWER_TIMEOUT_TENTHS}"
    typeset -f play_fault play_tool report_misuse run_second_helper run_tool \
      signal_helper wait_for_answer
    print -r -- 'play_tool "${0:t}" "$@"'
    print -r -- 'exit "$?"'
  )"

  mkdir -p -- "${SANDBOX}/tools"

  for played_tool in "${PLAYED_TOOLS[@]}"; do
    print -r -- "${stand_in_text}" > "${SANDBOX}/tools/${played_tool}"
    chmod 755 "${SANDBOX}/tools/${played_tool}"
  done

  return 0
}

# Does what a fault says in place of a tool, or once the tool has run.
#
# - It takes the fault, its detail, the tool and the tool's arguments.
play_fault() {
  local detail="${2}" fault="${1}"

  shift 2

  case "${fault}" in
    fail)
      print -r -u2 -- "${1}: failing, as the test asked"

      return 1
      ;;
    hold)
      wait_for_answer
      ;;
    lock)
      run_tool "$@"
      touch "${detail}"
      chmod 444 "${detail}"
      ;;
    print)
      print -r -- "${detail}"
      ;;
    rerun)
      run_second_helper
      ;;
    signal)
      run_tool "$@"
      signal_helper "${detail}"
      ;;
    touch)
      touch "${detail}"
      ;;
    *)
      report_misuse "no such fault: ${fault}"
      ;;
  esac

  return "$?"
}

# Plays one of the helper's tools, at its next call.
play_tool() {
  local argument detail fault fault_call fault_tool tool="${1}"
  local -i call_number=0

  shift

  for argument in "$@"; do
    if [[ ${argument} == /* && ${argument} != "${SANDBOX}"/* ]]; then
      report_misuse "${tool} was given ${argument}"

      return 99
    fi
  done

  print -r -- "$*" >> "${SANDBOX}/calls-${tool}"
  call_number="$(grep -c '' "${SANDBOX}/calls-${tool}")"

  while read -r fault_tool fault_call fault detail; do
    if [[ ${fault_tool} == "${tool}" &&
      ${fault_call} == (every|${call_number}) ]]; then
      play_fault "${fault}" "${detail}" "${tool}" "$@"

      return "$?"
    fi
  done < "${SANDBOX}/faults"

  run_tool "${tool}" "$@"

  return "$?"
}

# Records that a stand-in was used in a way no test means, which fails the run.
report_misuse() {
  print -r -- "${1}" >> "${SANDBOX}/misuse"

  return 98
}

# Runs another copy of the helper to its end, keeping its output and status.
run_second_helper() {
  "${SANDBOX}/libexec/pam-duo-macos-updater-root" "${SANDBOX}/new.so" \
    "${(l:64::0:):-}" run.2 > "${SANDBOX}/second-output" 2>&1
  print -r -- "$?" > "${SANDBOX}/second-status"

  return 0
}

# Runs the real tool, changed only where the real one would need root.
#
# - `sleep` and `sync` are the exceptions, and return at once. The helper's wait
#   is counted in calls and takes no time, and no test flushes this Mac's disks.
run_tool() {
  local stat_text tool="${1}"

  shift

  case "${tool}" in
    install)
      if [[ ${(j: :)@[1,6]} != "-o root -g wheel -m 755" ]]; then
        report_misuse "install was given $*"

        return 98
      fi

      command install -m 755 "${@[7,-1]}"
      ;;
    sleep | sync)
      return 0
      ;;
    stat)
      # This user's files count as root's, and their group as wheel.
      if ! stat_text="$(command stat "$@")"; then
        return 1
      fi

      if [[ ${stat_text} == *:*:* ]]; then
        print -r -- "root:wheel:${stat_text##*:}"
      else
        print -r -- "root:${stat_text##*:}"
      fi
      ;;
    *)
      command "${tool}" "$@"
      ;;
  esac

  return "$?"
}

# Says what the stand-in tools do, one fault an argument.
#
# - Each is `<tool> <call> <fault> <detail>`, where the call counts that tool's
#   calls from 1, or is `every`:
#
#   - `fail` fails without running the tool;
#   - `hold` waits for an approval, or for the test to deny it;
#   - `lock` runs the tool, then makes the file named unwritable;
#   - `print` prints the text, or nothing, without running the tool;
#   - `rerun` runs a second helper to its end;
#   - `signal` runs the tool, then sends the helper that signal;
#   - `touch` makes the file named, as an approval does.
set_faults() {
  print -rl -- "$@" > "${SANDBOX}/faults"

  return "$?"
}

# Sends the waiting helper a signal.
signal_helper() {
  if ! kill "-${1:?}" "$(< "${SANDBOX}/helper-pid")"; then
    report_misuse "the helper had already ended at ${1}"

    return 98
  fi

  return 0
}

# Waits for an approval, or for a test's sudo to refuse one.
wait_for_answer() {
  local -i waited=0

  while ((waited < ANSWER_TIMEOUT_TENTHS)); do
    if [[ -e ${SANDBOX}/confirmed || -e ${SANDBOX}/denied ]]; then
      return 0
    fi

    sleep 0.1
    waited=$((waited + 1))
  done

  report_misuse "no answer came"

  return 98
}
