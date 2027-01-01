# Reads which versions a built Duo PAM module holds.

# The versions a module has built in, set by read_module_versions.
typeset -g module_duo="" module_openssl=""

# Prints the version in each name the module gives Duo's service, which looks
# like "pam_duo/2.3.0".
#
# - A bare version could be any library's, so those don't count.
#
# - A version with anything after it, such as "-rc1", isn't a release's, and
#   couldn't be compared with one.
list_duo_versions() {
  if ((${#} != 1)); then
    fail "list_duo_versions needs a module's text"

    return 1
  fi

  print -r -- "${1}" | sed -nE 's/^pam_duo\/([0-9]+\.[0-9]+\.[0-9]+)$/\1/p'

  return 0
}

# Prints the version in each of OpenSSL's version texts, which look like
# "OpenSSL 3.5.9 29 Sep 2026".
list_openssl_versions() {
  if ((${#} != 1)); then
    fail "list_openssl_versions needs a module's text"

    return 1
  fi

  print -r -- "${1}" \
    | sed -nE 's/^OpenSSL ([0-9]+\.[0-9]+\.[0-9]+) .*/\1/p'

  return 0
}

# Sets module_openssl and module_duo from the strings inside a module.
#
# - Anything but exactly one match is an error, rather than a guess.
#
# - The lists are left unquoted, so no match gives an empty list. Quoted, it
#   would give one empty item, which would pass as a version.
read_module_versions() {
  if ((${#} != 1)); then
    fail "read_module_versions needs a module"

    return 1
  fi

  local module="${1}" text
  local -a versions

  if ! text="$(strings "${module}")"; then
    fail "couldn't read ${module}"

    return 1
  fi

  versions=(${(u)${(f)"$(list_openssl_versions "${text}")"}})

  if ((${#versions} != 1)); then
    fail "expected one OpenSSL version in ${module}, found:" \
      "${versions[*]:-none}"

    return 1
  fi

  typeset -g module_openssl="${versions[1]}"

  versions=(${(u)${(f)"$(list_duo_versions "${text}")"}})

  if ((${#versions} != 1)); then
    fail "expected one duo_unix version in ${module}, found:" \
      "${versions[*]:-none}"

    return 1
  fi

  typeset -g module_duo="${versions[1]}"

  return 0
}
