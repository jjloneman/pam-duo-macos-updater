#!/bin/zsh -f
emulate -R zsh
setopt no_short_loops no_unset pipe_fail typeset_silent \
  warn_create_global warn_nested_var
unset CDPATH
path=(/usr/bin /bin /usr/sbin /sbin)
hash -r

# Proves an install can tell whether Touch ID could pass its second approval in
# Duo's place, from stand-ins for sudo's PAM configs and Apple's module.
#
# - Only a real run can show what Touch ID itself does.

# A line that turns Duo on.
typeset -gr DUO_LINE="auth sufficient pam_duo.so"

typeset -gr LIB_DIR="${0:A:h:h}/lib"

# A line that turns Touch ID on.
typeset -gr TOUCH_ID_LINE="auth sufficient pam_tid.so"

source "${0:A:h}/helpers.zsh"
source "${0:A:h}/module_helpers.zsh"
source "${LIB_DIR}/logging.zsh"
source "${LIB_DIR}/touch_id.zsh"

# Tests Touch ID set up in a config that sudo's own only include.
test_included() {
  local include_line included_file="${SANDBOX}/shared"

  describe "is_touch_id_kept_out, when sudo's configs include another"
  test_case "refuses when that one turns Touch ID on"

  for include_line in "auth include shared" "AUTH Include shared # both" \
    $'-auth\tsubstack\tshared' "auth include ${included_file}"; do
    # Given - sudo_local includes it, by name or by path
    write_touch_id_setup "auth include sudo_local" "${include_line}" ""
    print -r -- "${TOUCH_ID_LINE}" > "${included_file}"

    # When/Then - it refuses, and names the file to change
    call is_touch_id_kept_out
    expect_equal "${include_line}" "1" "${CALL_STATUS}"
    expect_contains "${include_line}, file" \
      "comment out pam_tid in ${included_file} until" "${last_error}"
  done

  test_case "ends when they include each other, or a file that isn't there"

  # Given - a loop, with a missing file named in it
  write_touch_id_setup "auth include sudo_local" "auth include shared" ""
  print -rl -- "auth include sudo" "auth include missing" > "${included_file}"

  # When/Then - none of them uses Touch ID
  call is_touch_id_kept_out
  expect_equal "loop" "0" "${CALL_STATUS}"

  test_case "ignores an include that's only in a comment"

  # When/Then - the file it names isn't read
  write_touch_id_setup "${DUO_LINE} # include shared" "# auth include shared" ""
  print -r -- "${TOUCH_ID_LINE}" > "${included_file}"
  call is_touch_id_kept_out
  expect_equal "comment" "0" "${CALL_STATUS}"

  return 0
}

# Tests the settings under which Touch ID can't pass the proof.
test_kept_out() {
  describe "is_touch_id_kept_out"
  test_case "succeeds when sudo doesn't use Touch ID"

  # When/Then - neither config is there
  call is_touch_id_kept_out
  expect_equal "no configs" "0" "${CALL_STATUS}"

  # When/Then - it's only in comments, whether whole lines or a line's end
  write_touch_id_setup "  # ${TOUCH_ID_LINE}" \
    "${DUO_LINE} # before pam_tid.so" ""
  call is_touch_id_kept_out
  expect_equal "comments" "0" "${CALL_STATUS}"
  expect_equal "comments' output" "" "${CALL_OUTPUT}"

  test_case "succeeds when Touch ID declines sudo -A"

  # Given - a compiled module that knows sudo's askpass mode, in binary
  write_touch_id_setup "${DUO_LINE}" "${TOUCH_ID_LINE}" \
    $'\x01\xff\x00askpass-enabled\x00\xfe'

  # When/Then - it's listed, and that's fine
  call is_touch_id_kept_out
  expect_equal "declines" "0" "${CALL_STATUS}"

  return 0
}

# Tests the settings under which Touch ID could pass the proof for Duo.
test_let_in() {
  local touch_id_line

  describe "is_touch_id_kept_out, when Touch ID could pass the proof"
  test_case "refuses wherever it's listed, in any order and spelling"

  for touch_id_line in "${TOUCH_ID_LINE}" \
    $'auth\tsufficient\t/usr/lib/pam/pam_tid.so.2 # Touch ID' \
    "AUTH SUFFICIENT PAM_TID.SO"; do
    # When/Then - it's in sudo's own config, with a module that never declines
    write_touch_id_setup "${touch_id_line}" "${DUO_LINE}" "an old module"
    call is_touch_id_kept_out
    expect_equal "sudo: ${touch_id_line}" "1" "${CALL_STATUS}"

    # When/Then - it follows Duo in sudo_local, and the last line has no end
    write_touch_id_setup "${DUO_LINE}" "" "an old module"
    print -rn -- "${DUO_LINE}"$'\n'"${touch_id_line}" \
      > "${SUDO_LOCAL_CONFIG_FILE}"
    call is_touch_id_kept_out
    expect_equal "sudo_local: ${touch_id_line}" "1" "${CALL_STATUS}"
  done

  test_case "names every config to change at once"

  # Given - both of sudo's turn it on
  write_touch_id_setup "${TOUCH_ID_LINE}" "${TOUCH_ID_LINE}" "an old module"

  # When - checking
  call is_touch_id_kept_out

  # Then - it says what to do in each
  expect_equal "reason" "Touch ID could pass the second approval instead of \
Duo: comment out pam_tid in ${SUDO_CONFIG_FILE} and ${SUDO_LOCAL_CONFIG_FILE} \
until the install is done, or update macOS" "${last_error}"

  return 0
}

# Tests Touch ID settings that can't be read.
test_unknown() {
  describe "is_touch_id_kept_out, when it can't tell"
  test_case "refuses"

  # When/Then - Touch ID's module isn't where it should be
  write_touch_id_setup "${TOUCH_ID_LINE}" "" ""
  call is_touch_id_kept_out
  expect_equal "no module" "1" "${CALL_STATUS}"

  # When/Then - a config is there, but isn't a file that can be read
  write_touch_id_setup "" "" ""
  mkdir -- "${SUDO_CONFIG_FILE}"
  call is_touch_id_kept_out
  expect_equal "unreadable" "1" "${CALL_STATUS}"
  expect_equal "unreadable's reason" "can't read ${SUDO_CONFIG_FILE}, so \
can't tell whether Touch ID could pass the second approval" "${last_error}"

  test_case "refuses to run without its arguments"

  # When/Then - calling each function with none
  expect_needs_arguments is_pam_config_readable
  expect_needs_arguments is_touch_id_listed
  expect_needs_arguments list_included_configs

  return 0
}

# Writes sudo's two configs and Apple's Touch ID module.
#
# - It takes the text of each config, then the module's, and leaves out a file
#   whose text is empty.
write_touch_id_setup() {
  local file_text written_file

  for written_file in "${SUDO_CONFIG_FILE}" "${SUDO_LOCAL_CONFIG_FILE}" \
    "${TOUCH_ID_MODULE_PATH}"; do
    file_text="${1}"
    shift
    rm -f -- "${written_file}"

    if [[ -n ${file_text} ]]; then
      print -r -- "${file_text}" > "${written_file}"
    fi
  done

  return 0
}

run_module_tests "touch id" \
  test_included \
  test_kept_out \
  test_let_in \
  test_unknown
exit "$?"
