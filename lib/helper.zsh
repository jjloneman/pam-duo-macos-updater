# Checks the root-owned helper, and installs it from this repo's copy.

# Copies the helper into place as root, which takes a Duo approval.
copy_helper_as_root() {
  # The approval is the review: its push names this install.
  print -r -- "Approve this Duo push to install the helper as root:"

  if ! sudo install -d -o root -g wheel -m 755 "${HELPER_PATH:h}"; then
    fail "couldn't create ${HELPER_PATH:h}"

    return 1
  fi

  # -S replaces the file atomically, so nothing runs a half-written copy.
  if ! sudo install -S -o root -g wheel -m 755 "${HELPER_SOURCE}" \
    "${HELPER_PATH}"; then
    fail "couldn't install ${HELPER_PATH}"

    return 1
  fi

  return 0
}

# Shows changes to the helper, then installs it as root after a Duo approval.
install_helper() {
  # Installing takes an approval, which needs someone at a terminal.
  if ! is_terminal_attached; then
    fail "installing needs a terminal, for the Duo approval"

    return 1
  fi

  if [[ ! -r ${HELPER_SOURCE} ]]; then
    fail "${HELPER_SOURCE} is missing"

    return 1
  fi

  if is_helper_current 2> /dev/null; then
    print -r -- "${HELPER_PATH} is already current."

    return 0
  fi

  # Show what root would be about to run, so it can be reviewed first.
  if [[ -e ${HELPER_PATH} ]]; then
    diff -u "${HELPER_PATH}" "${HELPER_SOURCE}"
  fi

  if ! copy_helper_as_root; then
    return 1
  fi

  # Prove the result, rather than assuming it.
  if ! is_helper_current; then
    return 1
  fi

  print -r -- "Installed ${HELPER_PATH}."

  return 0
}

# Succeeds if the root-owned helper is safe and matches this repo's copy.
#
# - Root runs it after a Duo approval, so a difference needs a person's review.
is_helper_current() {
  if [[ ! -e ${HELPER_PATH} ]]; then
    fail "${HELPER_PATH} is missing: run pam-duo-macos-updater install-helper"

    return 1
  fi

  # Anything this user could write would defeat the point of the copy.
  if [[ $(stat -f '%Su:%Lp' "${HELPER_PATH}") != "${HELPER_OWNER_MODE}" ||
  $(stat -f '%Su:%Lp' "${HELPER_PATH:h}") != "${HELPER_OWNER_MODE}" ]]; then
    fail "${HELPER_PATH} and its folder must be owned by root, mode 755"

    return 1
  fi

  # A difference is either a change waiting for review, or tampering.
  if ! cmp -s "${HELPER_SOURCE}" "${HELPER_PATH}"; then
    fail "${HELPER_PATH} differs from the repo:" \
      "run pam-duo-macos-updater install-helper"

    return 1
  fi

  return 0
}
