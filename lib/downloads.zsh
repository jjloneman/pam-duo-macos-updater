# Fetches the releases' data, checksums and tarballs, and checks what arrives.

# Says whether a page of releases is the last one needed, for fetch_releases.
#
# - Anything but a list, such as an error's object, would otherwise look like a
#   page that isn't full.
typeset -gr PAGE_ROLE_FILTER='
  if type != "array" then error("not a list of releases")
  elif length < $page_size or any(.[]; .tag_name == $tag) then "last"
  else "more"
  end
'

# Downloads a file, and deletes it unless its checksum matches.
download_verified() {
  if ((${#} != 3)); then
    fail "download_verified needs a URL, a checksum and a destination"

    return 1
  fi

  local actual_checksum
  local url="${1}" checksum="${2}" destination="${3}"

  # -f fails on an HTTP error; retry a brief network problem.
  if ! curl -fsSL --retry "${NETWORK_RETRIES}" \
    --max-time "${DOWNLOAD_TIMEOUT_SECONDS}" -o "${destination}" "${url}"; then
    fail "couldn't download ${url}"

    return 1
  fi

  if ! actual_checksum="$(sha256_of "${destination}")"; then
    return 1
  fi

  # A mismatch could be corruption or tampering, and neither should be built.
  if [[ ${actual_checksum} != "${checksum}" ]]; then
    rm -f -- "${destination}"
    fail "checksum mismatch for ${url}: expected ${checksum}," \
      "got ${actual_checksum}"

    return 1
  fi

  return 0
}

# Prints the SHA-256 Duo publishes for a version.
#
# - Looked up on Duo's own page, as its release data has no checksums.
fetch_duo_checksum() {
  if ((${#} != 1)); then
    fail "fetch_duo_checksum needs a version"

    return 1
  fi

  local checksum page
  local version="${1}"

  if ! page="$(fetch_url "${DUO_CHECKSUMS_URL}")"; then
    fail "couldn't read Duo's checksums from ${DUO_CHECKSUMS_URL}"

    return 1
  fi

  # Each line is the checksum, then whitespace, then the tarball's name.
  #
  # - The pipeline's status isn't checked, as no match leaves it empty, which
  #   is checked below.
  checksum="$(print -r -- "${page}" \
    | grep -oE "[0-9a-f]{64}[[:space:]]+duo_unix-${version//./\\.}\\.tar\\.gz" \
    | head -n 1 | cut -d ' ' -f 1)"

  # No checksum means nothing to verify against, so don't guess.
  if [[ -z ${checksum} ]]; then
    fail "Duo's page lists no checksum for duo_unix ${version}"

    return 1
  fi

  print -r -- "${checksum}"

  return 0
}

# Prints the OpenSSL version Homebrew is on, and its checksum of that tarball.
#
# - Homebrew missing or failing isn't an error, as it's only a second opinion,
#   so this prints nothing useful then and still succeeds.
fetch_homebrew_openssl() {
  # .formulae[0] is the one formula asked about.
  brew info --json=v2 openssl@3 2> /dev/null | jq -r \
    '.formulae[0] | "\(.versions.stable) \(.urls.stable.checksum)"' \
    2> /dev/null

  return 0
}

# Prints the SHA-256 GitHub lists for an OpenSSL version.
#
# - It comes from the same release as the tarball, so on its own it can't show
#   that both were swapped.
#
# - Homebrew's record of the same file must match, but only while Homebrew is on
#   the same version. Otherwise nothing is compared, and nothing says so.
fetch_openssl_checksum() {
  if ((${#} != 1)); then
    fail "fetch_openssl_checksum needs a version"

    return 1
  fi

  local checksum homebrew_fields release
  local version="${1}" url="${OPENSSL_RELEASES_URL}/tags/openssl-${1}"

  if ! release="$(fetch_url "${url}")"; then
    fail "couldn't read OpenSSL ${version}'s release data from GitHub"

    return 1
  fi

  checksum="$(read_openssl_digest "${release}" "${version}")"

  # A release with no checksum can't be verified, so don't guess.
  if [[ -z ${checksum} ]]; then
    fail "GitHub lists no checksum for OpenSSL ${version}"

    return 1
  fi

  homebrew_fields="$(fetch_homebrew_openssl)"

  # Disagreement between the two sources is a reason to stop; a Homebrew on
  # another version, or unavailable, just has nothing to compare.
  if [[ ${homebrew_fields} == "${version} "* &&
    ${homebrew_fields} != "${version} ${checksum}" ]]; then
    fail "OpenSSL ${version}'s checksums differ between GitHub and Homebrew"

    return 1
  fi

  print -r -- "${checksum}"

  return 0
}

# Prints a repo's releases as one list, newest first.
#
# - It takes the releases URL and the installed release's tag, and reads pages
#   until one lists that tag. Everything published since is on those pages.
#
# - A page that isn't full is the last one. That tag is gone if none lists it.
fetch_releases() {
  if ((${#} != 2)); then
    fail "fetch_releases needs a URL and a tag"

    return 1
  fi

  local page_releases page_role releases=""
  local -i page page_limit="${MAX_RELEASE_PAGES}"

  for ((page = 1; page <= page_limit; page++)); do
    if ! page_releases="$(fetch_url \
      "${1}?per_page=${RELEASES_PER_PAGE}&page=${page}")"; then
      return 1
    fi

    # -e fails on a page that's empty, rather than reading on.
    if ! page_role="$(print -r -- "${page_releases}" | jq -re \
      --arg tag "${2}" --argjson page_size "${RELEASES_PER_PAGE}" \
      "${PAGE_ROLE_FILTER}")"; then
      return 1
    fi

    releases+="${page_releases}"$'\n'

    if [[ ${page_role} == last ]]; then
      # These are far too long to pass as an argument, so they're piped.
      print -r -- "${releases}" | jq -s add

      return "$?"
    fi
  done

  fail "${2} isn't in the newest $((page_limit * RELEASES_PER_PAGE)) releases"

  return 1
}

# Prints a URL's body, failing on any HTTP error.
fetch_url() {
  if ((${#} != 1)); then
    fail "fetch_url needs a URL"

    return 1
  fi

  # -f fails on an HTTP error, such as GitHub's rate limit; retry a brief
  # network problem.
  curl -fsSL --retry "${NETWORK_RETRIES}" \
    --max-time "${LOOKUP_TIMEOUT_SECONDS}" "${1}"

  return "$?"
}

# Prints the checksum in a GitHub release's data for OpenSSL's tarball.
#
# - Prints nothing when there's none, or the data can't be read, which the
#   caller checks for.
read_openssl_digest() {
  if ((${#} != 2)); then
    fail "read_openssl_digest needs release data and a version"

    return 1
  fi

  # .digest reads "sha256:<checksum>".
  print -r -- "${1}" \
    | jq -r --arg name "openssl-${2}.tar.gz" \
      '.assets[] | select(.name == $name) | .digest // empty' \
    | sed -n 's/^sha256://p'

  return 0
}

# Prints a file's SHA-256.
sha256_of() {
  if ((${#} != 1)); then
    fail "sha256_of needs a file"

    return 1
  fi

  local checksum_line

  if ! checksum_line="$(shasum -a 256 "${1}")"; then
    fail "couldn't read ${1} to calculate its checksum"

    return 1
  fi

  # The checksum comes first in shasum's output.
  print -r -- "${checksum_line%% *}"

  return 0
}
