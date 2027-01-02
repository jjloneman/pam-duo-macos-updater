# Reads the published releases, and chooses which versions to install.
#
# - load_release_state and choose_targets return their results through the
#   globals below, so they must run in the main shell, in that order.

# What's installed, the newest release, and the newest past the moratorium,
# set by load_release_state.
typeset -g installed_duo="" installed_openssl=""
typeset -g latest_duo="" latest_openssl=""
typeset -g latest_duo_published=0 latest_openssl_published=0
typeset -g eligible_duo="" eligible_openssl=""

# Whether the installed versions are still listed, as `true` or `false`.
typeset -g duo_listed="" openssl_listed=""

# What to build, set by choose_targets.
typeset -g target_duo="" target_openssl=""

# Picks four fields out of a repo's releases, for release_fields.
#
# - select drops drafts, prereleases, and other series.
#
# - fromdateiso8601 turns the publish time into seconds since the epoch.
#
# - A series with no releases is an error, not "up to date".
#
# - Sorting compares version parts as numbers, as 3.5.10 sorts after 3.5.9.
typeset -gr RELEASE_FIELDS_FILTER='
  [
    .[]
    | select((.draft or .prerelease) | not)
    | select(.tag_name | test($pattern))
    | {
        version: (.tag_name | ltrimstr($prefix)),
        published: (.published_at | fromdateiso8601)
      }
  ]
  | sort_by(.version | split(".") | map(tonumber))
  | if length == 0 then error("no matching releases") else . end
  | [
      last.version,
      last.published,
      (map(select(.published <= $cutoff)) | last | .version // "none"),
      (map(.version) | index($installed) != null)
    ]
  | @tsv
'

# Succeeds if both installed releases are still listed.
are_releases_listed() {
  if [[ ${openssl_listed} == true && ${duo_listed} == true ]]; then
    return 0
  fi

  return 1
}

# Sets the targets to the newest allowed versions, never going backward.
choose_targets() {
  local newest_duo newest_openssl
  local -i newest_status

  newest_openssl="$(newer_version "${installed_openssl}" "${eligible_openssl}")"
  newest_duo="$(newer_version "${installed_duo}" "${eligible_duo}")"
  newest_status="$?"

  typeset -g target_openssl="${newest_openssl}" target_duo="${newest_duo}"

  return "${newest_status}"
}

# Prints what's going to change, in one line.
describe_targets() {
  # OpenSSL and Duo are reported separately, as either can change alone.
  print -r -- "Ready: OpenSSL ${installed_openssl} -> ${target_openssl}," \
    "duo_unix ${installed_duo} -> ${target_duo}"

  return 0
}

# Succeeds if OpenSSL's series has no more than this many days of support left.
is_series_ending() {
  if ((${#} != 1)); then
    fail "is_series_ending needs a number of days"

    return 1
  fi

  local ends seconds_left

  # -j and -f parse the date without changing the clock.
  ends="$(date -j -f %F "${OPENSSL_SUPPORT_ENDS}" +%s)"
  seconds_left="$(to_seconds days="${1}")"

  if (($(date +%s) + seconds_left >= ends)); then
    return 0
  fi

  return 1
}

# Succeeds if a target differs from what's installed.
is_update_ready() {
  if [[ ${target_openssl} != "${installed_openssl}" ||
    ${target_duo} != "${installed_duo}" ]]; then
    return 0
  fi

  return 1
}

# Sets what's available of Duo's stable releases, given the cutoff.
load_duo_releases() {
  if ((${#} != 1)); then
    fail "load_duo_releases needs a cutoff"

    return 1
  fi

  local eligible fields is_listed latest published _extra_fields

  if ! fields="$(release_fields "${DUO_RELEASES_URL}" duo_unix- \
    '^duo_unix-[0-9]+\.[0-9]+\.[0-9]+$' "${1}" "${installed_duo}")"; then
    fail "couldn't read duo_unix's releases from GitHub"

    return 1
  fi

  IFS=$'\t' read -r latest published eligible is_listed _extra_fields \
    <<< "${fields}"

  typeset -g latest_duo="${latest}" latest_duo_published="${published}"
  typeset -g eligible_duo="${eligible}" duo_listed="${is_listed}"

  return 0
}

# Sets the installed versions, from the module itself.
load_installed_versions() {
  # What's in the module is what's actually running, whatever was last built.
  if ! read_module_versions "${PAM_MODULE_PATH}"; then
    return 1
  fi

  typeset -g installed_openssl="${module_openssl}"
  typeset -g installed_duo="${module_duo}"

  return 0
}

# Sets what's available in OpenSSL's long-term-support series, given the cutoff.
load_openssl_releases() {
  if ((${#} != 1)); then
    fail "load_openssl_releases needs a cutoff"

    return 1
  fi

  local eligible fields is_listed latest published _extra_fields

  if ! fields="$(release_fields "${OPENSSL_RELEASES_URL}" openssl- \
    "^openssl-${OPENSSL_SERIES//./\\.}\\.[0-9]+\$" "${1}" \
    "${installed_openssl}")"; then
    fail "couldn't read OpenSSL's releases from GitHub"

    return 1
  fi

  IFS=$'\t' read -r latest published eligible is_listed _extra_fields \
    <<< "${fields}"

  typeset -g latest_openssl="${latest}" latest_openssl_published="${published}"
  typeset -g eligible_openssl="${eligible}" openssl_listed="${is_listed}"

  return 0
}

# Sets the installed and available versions, given the cutoff for eligibility.
#
# - The cutoff is the newest publish time a release may have and still be
#   eligible.
load_release_state() {
  if ((${#} != 1)); then
    fail "load_release_state needs a cutoff"

    return 1
  fi

  if ! load_installed_versions; then
    return 1
  fi

  if ! load_openssl_releases "${1}"; then
    return 1
  fi

  if ! load_duo_releases "${1}"; then
    return 1
  fi

  return 0
}

# Prints the newest publish time that's past the moratorium.
moratorium_cutoff() {
  # A release published at or before this moment has waited long enough.
  print -r -- "$(($(date +%s) - $(to_seconds days="${MORATORIUM_DAYS}")))"

  return 0
}

# Prints the newer of two versions, the installed one first.
newer_version() {
  if ((${#} != 2)); then
    fail "newer_version needs two versions"

    return 1
  fi

  # An eligible version of "none" never wins, as there's nothing to choose.
  if [[ ${2} == none ]]; then
    print -r -- "${1}"
  elif is-at-least "${2}" "${1}"; then
    print -r -- "${1}"
  else
    print -r -- "${2}"
  fi

  return 0
}

# Prints one line about a repo's releases, as tab-separated fields.
#
# - The fields: newest version, when it was published, newest version past the
#   cutoff (or "none"), and whether the installed version is still listed.
#
# - It takes the releases URL, tag prefix, tag pattern, cutoff, and the
#   installed version.
release_fields() {
  if ((${#} != 5)); then
    fail "release_fields needs a URL, prefix, pattern, cutoff and version"

    return 1
  fi

  local releases
  local url="${1}" prefix="${2}" pattern="${3}" cutoff="${4}" installed="${5}"

  if ! releases="$(fetch_releases "${url}" "${prefix}${installed}")"; then
    return 1
  fi

  print -r -- "${releases}" | jq -re --arg prefix "${prefix}" \
    --arg pattern "${pattern}" --arg installed "${installed}" \
    --argjson cutoff "${cutoff}" "${RELEASE_FIELDS_FILTER}"

  return "$?"
}

# Warns if OpenSSL's series is close to the end of its support, returning 1 once
# it's too close to leave.
warn_if_series_ending() {
  if ! is_series_ending "${OPENSSL_SUPPORT_WARNING_DAYS}"; then
    return 0
  fi

  # Say what's needed, as OPENSSL_SERIES has to be changed by hand.
  print -r -u2 -- "WARNING: OpenSSL ${OPENSSL_SERIES} support ends" \
    "${OPENSSL_SUPPORT_ENDS}; choose its successor in pam-duo-macos-updater."

  if is_series_ending "${OPENSSL_SUPPORT_FAILURE_DAYS}"; then
    return 1
  fi

  return 0
}
