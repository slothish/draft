#!/usr/bin/env bash
# Usage: check-immutable-posts.sh BASE HEAD
# Published posts are immutable; only the newest post at BASE (latest
# frontmatter date) may be modified, deleted or renamed. Adding posts is free.
# If any post at BASE has no parseable date, the newest is unknown and no
# existing post may change.
set -euo pipefail
export LC_ALL=C

posts_dir=content/posts

if [ "$#" -ne 2 ]; then
  echo "usage: $0 BASE HEAD" >&2
  exit 2
fi
base=$1
head=$2

if [[ -z $base || $base =~ ^0+$ ]] || ! git rev-parse --verify --quiet "$base^{commit}" >/dev/null; then
  echo "cannot determine base: '$base' is not a commit in this repository" >&2
  exit 1
fi
if ! git rev-parse --verify --quiet "$head^{commit}" >/dev/null; then
  echo "cannot determine head: '$head' is not a commit in this repository" >&2
  exit 1
fi
if ! git merge-base --is-ancestor "$base" "$head"; then
  echo "refused: base $base is not an ancestor of head $head" >&2
  exit 1
fi

# Prints the frontmatter date of BASE:$1 as epoch seconds; fails if missing or
# unparseable. Only YAML (---) frontmatter with a plain ISO 8601 date counts.
# Hugo matches keys case-insensitively, so date:/Date:/DATE: all count; more
# than one is ambiguous and fails.
post_epoch() {
  local raw q
  raw=$(git show "$base:$1" | awk '
    { sub(/\r$/, "") }
    NR == 1 { if ($0 != "---") exit; next }
    $0 == "---" { if (n == 1) print val; exit }
    tolower(substr($0, 1, 5)) == "date:" { n++; val = substr($0, 6); sub(/^[ \t]*/, "", val) }
  ')
  raw=${raw%"${raw##*[![:space:]]}"}
  q=${raw:0:1}
  if [[ ${#raw} -ge 2 && ( $q == '"' || $q == "'" ) && ${raw: -1} == "$q" ]]; then
    raw=${raw:1:${#raw}-2}
  fi
  # GNU date accepts relative words ("now", "next year") too; require the
  # whole value to be an ISO date.
  [[ $raw =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}([T\ ][0-9]{2}:[0-9]{2}(:[0-9]{2}(\.[0-9]+)?)?(Z|[+-][0-9]{2}:[0-9]{2})?)?$ ]] || return 1
  date -d "$raw" +%s 2>/dev/null
}

declare -A epoch=()
unparseable=()
newest=
while IFS= read -r -d '' path; do
  if e=$(post_epoch "$path"); then
    epoch[$path]=$e
    if [ -z "$newest" ] || [ "$e" -gt "$newest" ]; then
      newest=$e
    fi
  else
    unparseable+=("$path")
  fi
done < <(git ls-tree -r -z --name-only "$base" -- "$posts_dir/")

changes=$(mktemp)
trap 'rm -f "$changes"' EXIT
# Into a file, not a process substitution: a failing diff must abort, not
# read as "no changes".
git diff -z --name-status -M "$base" "$head" -- "$posts_dir/" >"$changes"

violations=0
check() {
  local path=$1 what=$2
  if [ -z "${epoch[$path]+set}" ]; then
    echo "$path: $what, but it has no parseable frontmatter date at $base (only the newest post may change)"
  elif [ "${#unparseable[@]}" -gt 0 ]; then
    echo "$path: $what, but the newest post at $base cannot be determined (unparseable dates)"
  elif [ "${epoch[$path]}" -ne "$newest" ]; then
    echo "$path: $what, but it is not the newest post at $base (published posts are immutable)"
  else
    return 0
  fi
  violations=$((violations + 1))
}

while IFS= read -r -d '' status; do
  IFS= read -r -d '' src
  case $status in
    A) ;;
    R*) IFS= read -r -d '' _dst; check "$src" renamed ;;
    C*) IFS= read -r -d '' _dst ;;
    D) check "$src" deleted ;;
    *) check "$src" modified ;;
  esac
done <"$changes"

if [ "$violations" -gt 0 ]; then
  for path in ${unparseable[@]+"${unparseable[@]}"}; do
    echo "$path: no parseable frontmatter date at $base"
  done
  exit 1
fi
echo "ok: no published post other than the newest changed between $base and $head"
