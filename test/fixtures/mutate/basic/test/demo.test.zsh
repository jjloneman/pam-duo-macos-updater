#!/bin/zsh -f
# Fails with a check's line for a wrong answer, and with none if it can't run.
source "${0:A:h:h}/lib/demo.zsh" || exit 1
(( ${+functions[is_big]} )) || exit 1

if is_big 4; then
  print -r -- "not ok: is_big › refuses 4" >&2
  exit 1
fi
