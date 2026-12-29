#!/usr/bin/env bash
# path-in-repo.sh LIST_FILE PATH: exits 0 when PATH, through `..` and
# symlinks, lies in a checkout of the repository that holds LIST_FILE, 1 when
# it lies elsewhere and 2 when LIST_FILE is in no repository
# (verification/FR-1141).
set -u
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR

# $2 with `.` and `..` resolved; `physical` as $1 follows each symlink first.
walk() {
  local rest=$2 real='' part target hops=0
  while [ -n "$rest" ]; do
    part=${rest%%/*}
    case "$rest" in */*) rest=${rest#*/} ;; *) rest='' ;; esac
    case "$part" in
    '' | .) ;;
    ..) real=${real%/*} ;;
    *)
      if [ "$1" = physical ] && [ "$hops" -lt 40 ] && target=$(readlink "$real/$part"); then
        hops=$((hops + 1))
        rest=$target/$rest
        case "$target" in /*) real='' ;; esac
      else
        real=$real/$part
      fi
      ;;
    esac
  done
  printf '%s' "${real:-/}"
}

# The git common directory of the nearest existing ancestor of $1.
repository() {
  local dir=$1
  while [ ! -d "$dir" ]; do dir=$(dirname "$dir"); done
  git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null
}

absolute() { case "$1" in /*) printf '%s' "$1" ;; *) printf '%s/%s' "$PWD" "$1" ;; esac; }

own=$(repository "$(walk physical "$(absolute "$1")")") || exit 2
path=$(absolute "$2")
# A shell follows a link before `..`, the Write tool drops `..` first.
for read in "$path" "$(walk lexical "$path")"; do
  [ "$(repository "$(walk physical "$read")")" = "$own" ] && exit 0
done
exit 1
