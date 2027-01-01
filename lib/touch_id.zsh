# Tells whether Touch ID could pass the approval that proves a new module, in
# Duo's place.

# Succeeds if a PAM config can be read.
is_pam_config_readable() {
  if ((${#} != 1)); then
    fail "is_pam_config_readable needs a PAM config"

    return 1
  fi

  if [[ -f ${1} && -r ${1} ]]; then
    return 0
  fi

  fail "can't read ${1}, so can't tell whether Touch ID could pass the second" \
    "approval"

  return 1
}

# Succeeds unless Touch ID could pass the approval that proves the new module.
#
# - sudo takes the first `sufficient` module that succeeds, so with a broken
#   Duo module, a fingerprint would pass it, in whichever order the two are
#   listed.
#
# - Apple's module declines without asking when sudo runs with -A, which
#   prove_module uses, but only since macOS 26. This looks for the name of that
#   setting in the module, rather than trusting a version number.
#
# - Otherwise, no config sudo reads may use Touch ID, nor any they include. Each
#   is read once, so ones that include each other still come to an end.
is_touch_id_kept_out() {
  local -aU config_files=("${SUDO_CONFIG_FILE}" "${SUDO_LOCAL_CONFIG_FILE}")
  local config_file
  local -a listed_in
  local -i position

  if grep -aqF askpass-enabled "${TOUCH_ID_MODULE_PATH}" 2> /dev/null; then
    return 0
  fi

  for ((position = 1; position <= ${#config_files}; position++)); do
    config_file="${config_files[position]}"

    # sudo_local is only there on a Mac that someone has set up.
    if [[ ! -e ${config_file} ]]; then
      continue
    fi

    if ! is_pam_config_readable "${config_file}"; then
      return 1
    fi

    config_files+=(${(f)"$(list_included_configs "${config_file}")"})

    if is_touch_id_listed "${config_file}"; then
      listed_in+=("${config_file}")
    fi
  done

  if ((${#listed_in} == 0)); then
    return 0
  fi

  fail "Touch ID could pass the second approval instead of Duo: comment out" \
    "pam_tid in ${(j: and :)listed_in} until the install is done, or update" \
    "macOS"

  return 1
}

# Succeeds if a PAM config uses Touch ID, rather than only mentioning it in a
# comment.
is_touch_id_listed() {
  if ((${#} != 1)); then
    fail "is_touch_id_listed needs a PAM config"

    return 1
  fi

  local config_line

  for config_line in "${(@f)$(< "${1}")}"; do
    if [[ ${(L)config_line%%\#*} == *pam_tid* ]]; then
      return 0
    fi
  done

  return 1
}

# Prints the path of each PAM config that another one includes, one a line.
#
# - A name that isn't a path is a file beside sudo's own config.
list_included_configs() {
  if ((${#} != 1)); then
    fail "list_included_configs needs a PAM config"

    return 1
  fi

  local config_line
  local -a line_words

  for config_line in "${(@f)$(< "${1}")}"; do
    # A line reads like "auth include sudo_local".
    line_words=(${=config_line%%\#*})

    if [[ ${(L)line_words[2]:-} != (include|substack) ]]; then
      continue
    fi

    if [[ ${line_words[3]:-} == /* ]]; then
      print -r -- "${line_words[3]}"
    else
      print -r -- "${SUDO_CONFIG_FILE:h}/${line_words[3]:-}"
    fi
  done

  return 0
}
