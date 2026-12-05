#!/usr/bin/env bash
# Builds throwaway git repos and runs check-immutable-posts.sh against them.
set -euo pipefail

script=$(cd "$(dirname "$0")" && pwd)/check-immutable-posts.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 XDG_CONFIG_HOME=$tmp
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

pass=0 fail=0 n=0

# post FILE DATE — writes a post; DATE "" omits the date line.
post() {
  mkdir -p content/posts
  {
    echo ---
    echo "title: \"$1\""
    [ -z "$2" ] || echo "date: $2"
    echo ---
    echo
    echo "Body of $1."
  } >"content/posts/$1"
}

# raw FILE TEXT — writes a post verbatim (printf %b: \r, \n expand).
raw() { mkdir -p content/posts && printf '%b' "$2" >"content/posts/$1"; }

commit() { git add -A && git commit -qm "$1" && git rev-parse HEAD; }

# new_repo — fresh repo in cwd with two dated posts; base commit in $base.
new_repo() {
  n=$((n + 1))
  mkdir "$tmp/r$n" && cd "$tmp/r$n"
  git init -q -b main
  mkdir -p content && echo "about" >content/about.md
  post old.md 2026-04-06T14:00:00+02:00
  post new.md 2026-05-10T00:00:00+02:00
  base=$(commit base)
}

# expect ok|fail NAME BASE HEAD [PATTERN] — fail requires rc 1 and PATTERN in output.
expect() {
  local want=$1 name=$2 b=$3 h=$4 pat=${5:-} out rc=0
  out=$("$script" "$b" "$h" 2>&1) || rc=$?
  if { [ "$want" = ok ] && [ "$rc" -eq 0 ]; } ||
    { [ "$want" = fail ] && [ "$rc" -eq 1 ] && grep -qF -- "$pat" <<<"$out"; }; then
    echo "PASS $name"
    pass=$((pass + 1))
  else
    echo "FAIL $name (want $want, rc=$rc): $out"
    fail=$((fail + 1))
  fi
}

new_repo
post newer.md 2026-06-01T00:00:00+02:00
expect ok "new post" "$base" "$(commit add)"

new_repo
echo edit >>content/posts/new.md
expect ok "edit newest" "$base" "$(commit edit)"

new_repo
echo edit >>content/posts/old.md
expect fail "edit older post" "$base" "$(commit edit)" "content/posts/old.md: modified"

new_repo
git rm -q content/posts/old.md
expect fail "delete older post" "$base" "$(commit del)" "content/posts/old.md: deleted"

new_repo
git mv content/posts/old.md content/posts/renamed.md
expect fail "rename older post" "$base" "$(commit mv)" "content/posts/old.md: renamed"

new_repo
echo edit >>content/about.md
expect ok "edit about.md" "$base" "$(commit about)"

# String order says a.md is newer; instant order says b.md (23:30Z > 23:00Z).
new_repo
post a.md 2026-07-01T01:00:00+02:00
post b.md 2026-06-30T23:30:00+00:00
base=$(commit offsets)
echo edit >>content/posts/b.md
h=$(commit edit-b)
expect ok "offsets: edit instant-newest" "$base" "$h"
echo edit >>content/posts/a.md
expect fail "offsets: edit string-newest" "$base" "$(commit edit-a)" "content/posts/a.md: modified"

new_repo
post nodate.md ""
base=$(commit nodate)
echo edit >>content/posts/nodate.md
expect fail "missing date on touched post" "$base" "$(commit edit)" "content/posts/nodate.md: modified, but it has no parseable"

new_repo
echo edit >>content/posts/new.md
h=$(commit edit)
expect fail "base all zeros" 0000000000000000000000000000000000000000 "$h" "cannot determine base"
expect fail "base unknown sha" 1234567890abcdef1234567890abcdef12345678 "$h" "cannot determine base"

new_repo
post newer.md 2026-06-01T00:00:00+02:00
echo edit >>content/posts/new.md
expect ok "add post and edit previous newest" "$base" "$(commit add+edit)"

# An unparseable newest post must not unlock the post before it.
new_repo
raw toml.md '+++\ndate = 2026-12-05T00:00:00+01:00\n+++\n\nBody.\n'
base=$(commit toml)
echo edit >>content/posts/new.md
expect fail "toml newest: edit older" "$base" "$(commit edit)" "content/posts/toml.md: no parseable"

new_repo
raw crlf.md '---\r\ntitle: "crlf"\r\ndate: 2026-12-05T00:00:00+01:00\r\n---\r\n\r\nBody.\r\n'
base=$(commit crlf)
echo edit >>content/posts/new.md
expect fail "crlf newest: edit older" "$base" "$(commit edit)" "content/posts/new.md: modified, but it is not the newest"

new_repo
post comment.md "2026-12-05T00:00:00+01:00 # c"
base=$(commit comment)
echo edit >>content/posts/new.md
expect fail "commented date newest: edit middle" "$base" "$(commit edit)" "content/posts/comment.md: no parseable"

new_repo
post words.md "2026-01-01 next year"
base=$(commit words)
echo edit >>content/posts/words.md
expect fail "trailing words: unparseable" "$base" "$(commit edit)" "content/posts/words.md: modified, but it has no parseable"

new_repo
post quoted.md '"2026-12-05T00:00:00+01:00"'
base=$(commit quoted)
echo edit >>content/posts/quoted.md
expect ok "quoted date parses" "$base" "$(commit edit)"

new_repo
git checkout -qb side
echo side >>content/about.md
side=$(commit side)
git checkout -q main
post newer.md 2026-06-01T00:00:00+02:00
expect fail "base not ancestor of head" "$side" "$(commit add)" "is not an ancestor"

# Same instant written with different offsets: both are newest.
new_repo
post a.md 2026-06-01T02:00:00+02:00
post b.md 2026-06-01T00:00:00Z
base=$(commit ties)
echo edit >>content/posts/a.md
expect ok "ties: edit first" "$base" "$(commit edit-a)"
echo edit >>content/posts/b.md
expect ok "ties: edit both" "$base" "$(commit edit-b)"

# Hugo date keys are case-insensitive and Date: beats date:; two keys are ambiguous.
new_repo
raw dup.md '---\ndate: 2020-01-01\nDate: 2026-11-01\n---\n\nBody.\n'
base=$(commit dup)
echo edit >>content/posts/new.md
expect fail "duplicate date keys: edit other" "$base" "$(commit edit)" "content/posts/dup.md: no parseable"

new_repo
raw capital.md '---\nDate: 2026-12-05T00:00:00+01:00\n---\n\nBody.\n'
base=$(commit capital)
echo edit >>content/posts/capital.md
expect ok "Date: key parses" "$base" "$(commit edit)"

new_repo
raw body.md '---\ntitle: "body"\n---\n\ndate: 2026-12-05\n---\n'
base=$(commit body)
echo edit >>content/posts/new.md
expect fail "date only in body: edit other" "$base" "$(commit edit)" "content/posts/body.md: no parseable"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ] && [ "$pass" -eq 23 ]
