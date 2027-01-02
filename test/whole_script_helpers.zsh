# What the whole-script tests share: a sandbox copy of the script, a curl and a
# brew that answer from files, and refusals of the tools no test may reach.
#
# - Set REPO_ROOT and source test/module_helpers.zsh before this. It also needs
#   the entry point, release and line-replacing helpers.
#
# - The copy finds the stand-ins first on its path, and has no Homebrew folder
#   on it. Its paths are replaced a whole line at a time, and a line that isn't
#   there exactly as written stops the test file.
#
# - Its home is in the sandbox, so its state and logs are too.

# Checks that a run passed, and that this is all that was ever sent.
expect_sent() {
  if ((${#} != 1)); then
    print -r -- "expect_sent needs the alert's text" >&2

    return 2
  fi

  expect_equal "status" "0" "${CALL_STATUS}"
  expect_equal "sent" "${1}" "$(read_if_present "${SANDBOX}/sent")"

  return 0
}

# Writes the copy's stand-in curl, brew and launchctl, and a refusal of each
# tool that could reach root or a real build.
#
# - launchctl only says how the job is, from `job-state`, and refuses anything
#   that would change one.
#
# - The refusal of make covers only a direct call. A build step runs with
#   CLEAN_PATH, so there the fake tarball, which can't be unpacked, is what
#   stops a real make.
make_script_tools() {
  local refused_tool
  local brew_answer='{"formulae":[{"versions":{"stable":"9.9.9"},'
  brew_answer+='"urls":{"stable":{"checksum":"none"}}}]}'

  mkdir -p -- "${SANDBOX}/tools"

  {
    print -r -- '#!/bin/zsh -f'
    print -r -- "typeset -gr SANDBOX=${(qq)SANDBOX}"
    typeset -f play_curl
    print -r -- 'play_curl "$@"'
  } > "${SANDBOX}/tools/curl"

  {
    print -r -- '#!/bin/zsh -f'
    print -r -- "print -r -- ${(qq)brew_answer}"
  } > "${SANDBOX}/tools/brew"

  for refused_tool in launchctl make sudo; do
    {
      print -r -- '#!/bin/zsh -f'

      if [[ ${refused_tool} == launchctl ]]; then
        print -r -- "if [[ \${1} == print ]]; then"
        print -r -- "  exec /bin/cat ${(qq)SANDBOX}/job-state"
        print -r -- "fi"
      fi

      print -r -- "print -r -- ${refused_tool} >> ${(qq)SANDBOX}/misuse"
      print -r -- 'exit 97'
    } > "${SANDBOX}/tools/${refused_tool}"
  done

  chmod 755 "${SANDBOX}"/tools/*

  return 0
}

# Sets what GitHub lists, from words like `openssl-3.5.9@40`, where the number
# is how many days old the release is.
#
# - Duo's installed release is always listed.
offer_releases() {
  releases_json "${(@M)@:#openssl-*}" > "${SANDBOX}/openssl.json"
  releases_json duo_unix-2.3.0@85 "${(@M)@:#duo_unix-*}" \
    > "${SANDBOX}/duo.json"

  return 0
}

# Answers as GitHub, Duo's site and ntfy would, from files in the sandbox.
#
# - Each tarball is the same text, whose checksum is in `tarball-sum`.
play_curl() {
  local url="${@[-1]}"
  local data_at output_at

  case "${url}" in
    *.tar.gz)
      output_at="${@[(ie)-o]}"
      cp "${SANDBOX}/tarball" "${@[output_at + 1]}"
      ;;
    https://api.github.com/repos/duosecurity/duo_unix/releases\?*)
      cat "${SANDBOX}/duo.json"
      ;;
    https://api.github.com/repos/openssl/openssl/releases/tags/*)
      print -r -- '{"assets":[{"name":"'"${url:t}.tar.gz"'","digest":"sha256:'"\
$(< "${SANDBOX}/tarball-sum")"'"}]}'
      ;;
    https://api.github.com/repos/openssl/openssl/releases\?*)
      cat "${SANDBOX}/openssl.json"
      ;;
    https://duo.com/docs/checksums)
      print -r -- "$(< "${SANDBOX}/tarball-sum") duo_unix-2.3.0.tar.gz"
      ;;
    https://ntfy.sh/test-topic)
      data_at="${@[(ie)-d]}"
      print -r -- "${@[data_at + 1]}" >> "${SANDBOX}/sent"
      ;;
    *)
      print -r -u2 -- "the stand-in curl doesn't know ${url}"

      return 22
      ;;
  esac

  return "$?"
}

# Sets up a copy of the script, with everything as it should be and nothing to
# update.
prepare_script() {
  local config_dir="${SANDBOX}/home/.config/pam-duo-macos-updater"
  local copy="${SANDBOX}/copy" tarball_sum
  local -i now

  copy_script "${copy}"
  rm -rf -- "${SANDBOX:?}"/{home,misuse,sent,tools}(N)
  mkdir -p -- "${config_dir}" "${SANDBOX}/libexec" "${copy}/libexec"
  print -r -- "test-topic" > "${config_dir}/ntfy-topic"
  cp -- "${REPO_ROOT}/libexec/pam-duo-macos-updater-root" "${copy}/libexec"
  typeset -g HELPER_PATH="${SANDBOX}/libexec/pam-duo-macos-updater-root"
  cp -- "${copy}/libexec/pam-duo-macos-updater-root" "${HELPER_PATH}"
  chmod 755 "${SANDBOX}/libexec" "${HELPER_PATH}"

  print -rl -- "OpenSSL 3.5.9 29 Sep 2026" "3.5.9" "pam_duo/2.3.0" \
    > "${PAM_MODULE_PATH}"
  print -rl -- $'\tstate = not running' $'\tlast exit code = 0' \
    > "${SANDBOX}/job-state"
  print -r -- "not a tarball" > "${SANDBOX}/tarball"
  tarball_sum="$(shasum -a 256 "${SANDBOX}/tarball")"
  print -r -- "${tarball_sum%% *}" > "${SANDBOX}/tarball-sum"

  now="$(date +%s)"
  typeset -gi FAKE_NOW="${now}"
  offer_releases openssl-3.5.9@40
  make_script_tools
  replace_script_lines "${copy}"

  return 0
}

# Points a copy of the script at the sandbox.
replace_script_lines() {
  if ((${#} != 1)); then
    print -r -- "replace_script_lines needs a copy of the script" >&2

    return 2
  fi

  local real_helper="/usr/local/libexec/pam-duo-macos-updater-root"
  local real_module="/usr/local/lib/pam/pam_duo.so"

  replace_lines "${REPO_ROOT}/bin/pam-duo-macos-updater" \
    "${1}/bin/pam-duo-macos-updater" \
    'path=(/usr/bin /bin /usr/sbin /sbin /opt/homebrew/bin)' \
    "path=(${(qq)SANDBOX}/tools /usr/bin /bin /usr/sbin /sbin)"

  replace_lines "${REPO_ROOT}/lib/paths.zsh" "${1}/lib/paths.zsh" \
    'typeset -gr CONFIRMED_FLAG="/var/run/pam-duo-macos-updater-confirmed"' \
    "typeset -gr CONFIRMED_FLAG=${(qq)CONFIRMED_FLAG}" \
    'typeset -gr HELPER_OWNER_MODE="root:755"' \
    "typeset -gr HELPER_OWNER_MODE='$(id -un):755'" \
    "typeset -gr HELPER_PATH=\"${real_helper}\"" \
    "typeset -gr HELPER_PATH=${(qq)HELPER_PATH}" \
    "typeset -gr PAM_MODULE_PATH=\"${real_module}\"" \
    "typeset -gr PAM_MODULE_PATH=${(qq)PAM_MODULE_PATH}" \
    'typeset -gr SUDO_CONFIG_FILE="/etc/pam.d/sudo"' \
    "typeset -gr SUDO_CONFIG_FILE=${(qq)SUDO_CONFIG_FILE}" \
    'typeset -gr SUDO_LOCAL_CONFIG_FILE="/etc/pam.d/sudo_local"' \
    "typeset -gr SUDO_LOCAL_CONFIG_FILE=${(qq)SUDO_LOCAL_CONFIG_FILE}" \
    'typeset -gr TOUCH_ID_MODULE_PATH="/usr/lib/pam/pam_tid.so.2"' \
    "typeset -gr TOUCH_ID_MODULE_PATH=${(qq)TOUCH_ID_MODULE_PATH}"

  return 0
}

# Runs the copy, and checks that it called no refused tool, and that zsh didn't
# warn about a variable's scope in what it printed, which the test runner can't
# see.
run_whole_script() {
  call run_script "${SANDBOX}/copy/bin/pam-duo-macos-updater" "$@"
  expect_equal "refused tools" "" "$(read_if_present "${SANDBOX}/misuse")"
  expect_missing "new globals" "created globally" "${CALL_OUTPUT}"
  expect_missing "changed globals" "set in enclosing scope" "${CALL_OUTPUT}"

  return 0
}
