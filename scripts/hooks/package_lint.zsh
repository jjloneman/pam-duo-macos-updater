# Runs the installed zsh linter on a git hook's export of a commit or the index.
#
# - Sourced by `.githooks/pre-commit` and `.githooks/pre-push`, so both find the
#   linter, read its version and run it the same way.
#
# - The rules come from the export's own config, and the linter from this
#   checkout's node_modules, found from this file's path. The current folder
#   would be the wrong place when a test runs a hook from a scratch repo.

# The config's name, which marks a commit the package can check.
typeset -gr LINT_CONFIG_NAME="zsh-lint.config.zsh"

# The npm package that holds the linter.
typeset -gr LINT_PACKAGE_NAME="@jjloneman/jj-kit-zsh-lint"

# This checkout's installed packages.
typeset -gr PACKAGES_DIR="${${(%):-%x}:A:h:h:h}/node_modules"

# Order: this reads LINT_PACKAGE_NAME and PACKAGES_DIR, so it follows them.
typeset -gr LINT_PACKAGE_DIR="${PACKAGES_DIR}/${LINT_PACKAGE_NAME}"

# Reports whether an export of the index can be linted, saying why if not.
#
# - It refuses a version other than the one the commit pins, since CI installs
#   that one and could then find something this run didn't.
can_lint_export() {
  if ((${#} != 1)); then
    print -r -- "can_lint_export needs a folder" >&2

    return 2
  fi

  if [[ ! -f ${1}/${LINT_CONFIG_NAME} ]]; then
    print -r -- "the index has no ${LINT_CONFIG_NAME}, so stage it too" >&2

    return 1
  fi

  if ! is_linter_installed; then
    return 1
  fi

  if ! is_installed_version_pinned "${1}"; then
    print -r -- "run pnpm install, and stage package.json if it changed" >&2

    return 1
  fi

  return 0
}

# Reports whether an export pins the installed version, saying why if not.
is_installed_version_pinned() {
  if ((${#} != 1)); then
    print -r -- "is_installed_version_pinned needs a folder" >&2

    return 2
  fi

  local installed_version pinned_version

  if ! installed_version="$(read_json_string \
    "${LINT_PACKAGE_DIR}/package.json" version)"; then
    print -r -- "could not read which ${LINT_PACKAGE_NAME} is installed" >&2

    return 1
  fi

  if ! pinned_version="$(read_json_string "${1}/package.json" \
    "devDependencies.${LINT_PACKAGE_NAME}")"; then
    pinned_version="no version"
  fi

  if [[ ${pinned_version} != "${installed_version}" ]]; then
    print -r -- "package.json pins ${pinned_version} of" \
      "${LINT_PACKAGE_NAME}, and ${installed_version} is installed" >&2

    return 1
  fi

  return 0
}

# Reports whether the linter is installed, saying how to install it if not.
is_linter_installed() {
  if [[ -x ${LINT_PACKAGE_DIR}/bin/jj-kit-zsh-lint ]]; then
    return 0
  fi

  print -r -- "${LINT_PACKAGE_NAME} isn't installed, so run pnpm install" >&2

  return 1
}

# Prints one string from a JSON file, or fails.
#
# - It uses macOS's plutil, as the hooks' pinned PATH has no Node.
#
# - `-expect string` makes an object fail. Without it, plutil prints the
#   object's keys and exits 0.
read_json_string() {
  if ((${#} != 2)); then
    print -r -- "read_json_string needs a file and a key path" >&2

    return 2
  fi

  plutil -extract "${2}" raw -expect string -o - -- "${1}" 2> /dev/null

  return "$?"
}

# Lints an export with the installed package and the export's own config.
#
# - `--no-git` walks the folder, so a temporary folder that happens to be inside
#   a git repo can't change which files are checked.
#
# Order: the hooks look for this function to tell that the whole file loaded,
# so it stays last.
run_package_lint() {
  if ((${#} != 1)); then
    print -r -- "run_package_lint needs a folder" >&2

    return 2
  fi

  "${LINT_PACKAGE_DIR}/bin/jj-kit-zsh-lint" --no-git --root "${1}"

  return "$?"
}
