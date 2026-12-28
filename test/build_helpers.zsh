# What the build tests share: stand-ins for the tools and modules a build uses,
# which record each step instead of running it.
#
# - Source this after test/module_helpers.zsh and the modules themselves, as it
#   replaces some of what they define.

# Stands in for df, whose last line's fourth field is what's free.
df() {
  print -rl -- "Filesystem 1G-blocks Used Available" "/dev/disk 99 9 ${FREE_GB}"

  return 0
}

# Stands in for `lib/downloads.zsh`.
download_verified() {
  record_call "download ${1} ${2} ${3#${build_dir}/}"
  succeeds "${3:t}"

  return "$?"
}

# Stands in for `lib/downloads.zsh`.
fetch_duo_checksum() {
  record_call "duo checksum ${1}"
  print -r -- "duo-sum"
  succeeds fetch_duo_checksum

  return "$?"
}

# Stands in for `lib/downloads.zsh`.
fetch_openssl_checksum() {
  record_call "openssl checksum ${1}"
  print -r -- "openssl-sum"
  succeeds fetch_openssl_checksum

  return "$?"
}

# Lists the build steps a full build runs, with the build's folder as `DIR`.
list_expected_calls() {
  print -r -- "openssl checksum 3.5.10
duo checksum 2.3.0
download https://openssl.test/download/openssl-3.5.10/openssl-3.5.10.tar.gz \
openssl-sum openssl-3.5.10.tar.gz
download https://duo.test/download/duo_unix-2.3.0.tar.gz duo-sum \
duo_unix-2.3.0.tar.gz
DIR: tar zxf DIR/openssl-3.5.10.tar.gz
DIR: tar zxf DIR/duo_unix-2.3.0.tar.gz
DIR/openssl-3.5.10: ./Configure darwin64-arm64-cc no-shared no-module \
no-engine no-tests --prefix=/test/openssl --openssldir=/test/duo/ssl
DIR/openssl-3.5.10: make -j8 build_libs
DIR/openssl-3.5.10: make install_dev DESTDIR=DIR/openssl-staged
DIR/duo_unix-2.3.0: ./configure --with-pam=/test/pam --prefix=/test/prefix \
--sysconfdir=/test/duo --with-openssl=DIR/openssl-staged/test/openssl
DIR/duo_unix-2.3.0: make CPPFLAGS=-include xlocale.h
verify DIR/pam_duo.so"

  return 0
}

# Prints the calls recorded, with the build's folder as `DIR`.
read_build_calls() {
  local calls

  calls="$(read_calls)"
  print -r -- "${calls//${build_dir}/DIR}"

  return 0
}

# Stands in for `lib/logging.zsh`, recording the folder and the command.
#
# - Duo's make leaves a module behind, unless a test names `module` as failing.
run_step() {
  local call_text="${2}: ${*[3,-1]}"

  record_call "${call_text}"

  if [[ -n ${FAILING_STEP} && ${call_text} == *"${FAILING_STEP}"* ]]; then
    fail "the step failed"

    return 1
  fi

  if [[ ${4} == CPPFLAGS=* ]]; then
    mkdir -p "${2}/pam_duo/.libs"

    if succeeds module; then
      print -r -- "built" > "${2}/pam_duo/.libs/pam_duo.so"
    fi
  fi

  return 0
}

# Stands in for sysctl, whose one use is counting processors.
sysctl() {
  print -r -- "8"

  return 0
}

# Stands in for uname.
uname() {
  print -r -- "${MACHINE}"

  return 0
}

# Stands in for `lib/verify.zsh`.
verify_module() {
  record_call "verify ${1}"
  succeeds verify_module

  return "$?"
}

# Stands in for the lookup of each tool a build uses.
whence() {
  succeeds "${1}"

  return "$?"
}

# Stands in for the check for the Command Line Tools.
xcode-select() {
  succeeds xcode-select

  return "$?"
}
