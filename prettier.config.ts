import { createZshConfig } from "@jjloneman/jj-kit-prettier-config/zsh";

/*
 * Everything under these paths is zsh, so name it for the zsh parser.
 *
 * - A zsh file outside them is parsed as bash, which fails on syntax such as
 *   `${${name%/}:t}` and the `(N)` glob qualifier.
 *
 * - `test/lint.test.zsh` fails when these and `zsh-lint.config.zsh` name
 *   different files.
 */
export default createZshConfig({
  files: [
    ".githooks/*",
    "bin/*",
    "lib/*.zsh",
    "libexec/*",
    "scripts/**/*.zsh",
    "test/**/*.zsh",
    "zsh-lint.config.zsh",
  ],
});
