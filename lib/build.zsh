# Builds OpenSSL and Duo's module from source, in a folder that's removed when
# the script exits.
#
# - build_module sets build_dir, so it must run in the main shell. Set inside
#   `$( )`, the script would never see it, and the folder would be left behind.

# The build's temporary folder, set by make_build_dir and removed by the script
# as it exits.
typeset -g build_dir=""

# Builds Duo's module against the staged OpenSSL.
#
# - The module ends up at pam_duo.so in the build folder.
build_duo() {
  if ((${#} != 1)); then
    fail "build_duo needs a log"

    return 1
  fi

  local log_file="${1}"
  local duo_source="${build_dir}/duo_unix-${target_duo}"

  print -r -- "Building duo_unix..."

  if ! run_step "${log_file}" "${duo_source}" ./configure \
    "--with-pam=${PAM_DIRECTORY}" "--prefix=${DUO_PREFIX}" \
    "--sysconfdir=${DUO_CONFIG_DIRECTORY}" \
    "--with-openssl=${build_dir}/openssl-staged${OPENSSL_PREFIX}"; then
    return 1
  fi

  # macOS declares strftime_l in xlocale.h, which Duo doesn't include.
  if ! run_step "${log_file}" "${duo_source}" make \
    'CPPFLAGS=-include xlocale.h'; then
    return 1
  fi

  # Move the module out of the source tree, to a path that's easy to pass on.
  if ! cp "${duo_source}/pam_duo/.libs/pam_duo.so" \
    "${build_dir}/pam_duo.so"; then
    fail "the build finished, but produced no pam_duo.so; see ${log_file}"

    return 1
  fi

  return 0
}

# Builds the chosen versions, and verifies the result, without installing it.
#
# - It sets build_dir, and the module ends up at pam_duo.so in it.
build_module() {
  if ((${#} != 1)); then
    fail "build_module needs a log"

    return 1
  fi

  local log_file="${1}"

  prune_build_logs

  if ! make_build_dir; then
    return 1
  fi

  if ! download_sources; then
    return 1
  fi

  if ! unpack_sources "${log_file}"; then
    return 1
  fi

  if ! build_openssl "${log_file}"; then
    return 1
  fi

  if ! build_duo "${log_file}"; then
    return 1
  fi

  # Refuse a module that doesn't pass every check.
  print -r -- "Verifying the module..."
  verify_module "${build_dir}/pam_duo.so"

  return "$?"
}

# Builds OpenSSL so that every path compiled in is root-owned.
#
# - --openssldir is why OpenSSL's config can't come from a user-writable file.
#
# - no-module and no-engine drop support for loading extra code.
build_openssl() {
  if ((${#} != 1)); then
    fail "build_openssl needs a log"

    return 1
  fi

  local log_file="${1}"
  local openssl_source="${build_dir}/openssl-${target_openssl}"

  print -r -- "Building OpenSSL, which takes about a minute..."

  if ! run_step "${log_file}" "${openssl_source}" ./Configure \
    darwin64-arm64-cc no-shared no-module no-engine no-tests \
    "--prefix=${OPENSSL_PREFIX}" "--openssldir=${OPENSSL_DIRECTORY}"; then
    return 1
  fi

  if ! run_step "${log_file}" "${openssl_source}" make \
    "-j$(sysctl -n hw.ncpu)" build_libs; then
    return 1
  fi

  # Copy only the headers and libraries into the staging folder.
  run_step "${log_file}" "${openssl_source}" make install_dev \
    "DESTDIR=${build_dir}/openssl-staged"

  return "$?"
}

# Downloads both tarballs into the build folder, and checks each one.
#
# - Both checksums are looked up before either download, so a missing one costs
#   no download.
download_sources() {
  local duo_checksum openssl_checksum
  local duo_name="duo_unix-${target_duo}"
  local openssl_name="openssl-${target_openssl}"

  if ! openssl_checksum="$(fetch_openssl_checksum "${target_openssl}")"; then
    return 1
  fi

  if ! duo_checksum="$(fetch_duo_checksum "${target_duo}")"; then
    return 1
  fi

  print -r -- "Downloading OpenSSL ${target_openssl}..."

  if ! download_verified \
    "${OPENSSL_DOWNLOAD_URL}/${openssl_name}/${openssl_name}.tar.gz" \
    "${openssl_checksum}" "${build_dir}/${openssl_name}.tar.gz"; then
    return 1
  fi

  print -r -- "Downloading duo_unix ${target_duo}..."
  download_verified "${DUO_DOWNLOAD_URL}/${duo_name}.tar.gz" \
    "${duo_checksum}" "${build_dir}/${duo_name}.tar.gz"

  return "$?"
}

# Succeeds if every tool a build uses is there, and names one that isn't.
has_build_tools() {
  local tool

  for tool in cc curl file jq make nm otool perl shasum strings tar; do
    if ! whence "${tool}" > /dev/null; then
      fail "${tool} is missing, and the build needs it"

      return 1
    fi
  done

  return 0
}

# Succeeds if there's enough space to build in, and says so if there isn't.
has_free_space() {
  local free_gb

  # df -g reports whole gigabytes; field 4 of its last line is what's free.
  free_gb="$(df -g "${STATE_DIR}" | awk 'END { print $4 }')"

  if ((free_gb < MIN_FREE_GB)); then
    fail "only ${free_gb} GB is free, and a build needs ${MIN_FREE_GB} GB"

    return 1
  fi

  return 0
}

# Creates the build's folder beside this script's state, and sets build_dir to
# it.
#
# - It makes room first, and only then checks the free space, or what earlier
#   builds left could fill the disk and stop the build that would remove it.
make_build_dir() {
  local new_build_dir

  remove_stale_builds

  if ! has_free_space; then
    return 1
  fi

  new_build_dir="$(mktemp -d "${STATE_DIR}/build.XXXXXX")"
  typeset -g build_dir="${new_build_dir}"

  # mktemp failing leaves nowhere to work.
  if [[ -z ${build_dir} || ! -d ${build_dir} ]]; then
    fail "couldn't create a build directory in ${STATE_DIR}"

    return 1
  fi

  return 0
}

# Prints the path of a new build's log, named by when it started.
name_build_log() {
  print -r -- "${LOG_DIR}/build-$(date +%Y%m%d-%H%M%S).log"

  return 0
}

# Checks what a build needs, so it fails now rather than minutes in.
preflight() {
  # OpenSSL is configured for this exact architecture.
  if [[ $(uname -m) != arm64 ]]; then
    fail "the build only targets arm64, not $(uname -m)"

    return 1
  fi

  # Without the Command Line Tools, these commands open a dialog and hang.
  if ! xcode-select -p > /dev/null 2>&1; then
    fail "the Command Line Tools are missing: run xcode-select --install"

    return 1
  fi

  has_build_tools

  return "$?"
}

# Deletes all but the most recent build logs.
prune_build_logs() {
  local -a build_logs

  # `om` sorts by when each was last changed, newest first.
  build_logs=("${LOG_DIR}"/build-*.log(Nom))
  rm -f -- "${(@)build_logs[KEPT_BUILD_LOGS+1,-1]}"

  return 0
}

# Removes the folders of builds that were stopped before they could clean up,
# such as by Ctrl+C.
#
# - Only a run that holds the lock may call it, as a folder could otherwise be
#   another run's build.
#
# - One that can't be removed is only a warning, as all it does is waste space.
#   A stopped build's compiler may still be writing to it.
remove_stale_builds() {
  local stale_build

  # `/` matches only folders, so never a link to one.
  for stale_build in "${STATE_DIR}"/build.*(N/); do
    if ! rm -rf -- "${stale_build}"; then
      print -r -u2 -- "pam-duo-macos-updater: couldn't remove ${stale_build}," \
        "left by an earlier build"
    fi
  done

  return 0
}

# Unpacks both tarballs beside themselves.
unpack_sources() {
  if ((${#} != 1)); then
    fail "unpack_sources needs a log"

    return 1
  fi

  local tarball

  for tarball in "openssl-${target_openssl}" "duo_unix-${target_duo}"; do
    if ! run_step "${1}" "${build_dir}" tar zxf \
      "${build_dir}/${tarball}.tar.gz"; then
      return 1
    fi
  done

  return 0
}
