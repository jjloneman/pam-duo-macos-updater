/*
 * Prints the files Prettier formats as zsh, out of a list on stdin.
 *
 * - `test/lint.test.zsh` compares them with the files the zsh linter checks, so
 *   `prettier.config.ts` and `zsh-lint.config.zsh` can't drift apart.
 *
 * - Run it from the repo to check. It reads NUL-separated paths, as
 *   `git ls-files -z` prints them, and prints one path per line.
 */

import { lstatSync } from "node:fs";
import { text } from "node:stream/consumers";

import { createZshConfig } from "@jjloneman/jj-kit-prettier-config/zsh";
import { getFileInfo, resolveConfig } from "prettier";

/** The files Prettier leaves alone, as its command reads them by default. */
const IGNORE_FILES = [".gitignore", ".prettierignore"];

/** How the shared config marks a file as zsh, rather than another shell. */
const ZSH_VARIANT = createZshConfig({ files: "*" }).overrides.at(-1).options
  .variant;

/**
 * Whether Prettier formats a file, and as zsh.
 *
 * @param {string} path - the file, from the current folder
 * @returns {Promise<boolean>} `false` for a symlink or a file git still tracks
 *   after it was deleted
 */
async function isFormattedAsZsh(path) {
  if (!lstatSync(path, { throwIfNoEntry: false })?.isFile()) {
    return false;
  }

  const { ignored } = await getFileInfo(path, { ignorePath: IGNORE_FILES });
  const config = await resolveConfig(path);

  return !ignored && config?.variant === ZSH_VARIANT;
}

if (ZSH_VARIANT === undefined) {
  throw new Error("the shared Prettier config no longer marks zsh files");
}

for (const path of (await text(process.stdin)).split("\0")) {
  if (path !== "" && (await isFormattedAsZsh(path))) {
    console.log(path);
  }
}
