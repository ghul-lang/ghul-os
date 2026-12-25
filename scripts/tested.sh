#!/bin/bash
# Prints `tested=true` if the CI run of the pull request that made a commit on
# main passed on the same files, and `tested=false` if not. When a request to
# GitHub fails, the answer is false, so the files are tested again.
#
#   scripts/tested.sh <owner/repository> <commit>

set -uo pipefail

repository=$1
commit=$2

no() {
    echo "$1" >&2
    echo tested=false
    exit 0
}

tree() {
    gh api "repos/$repository/git/commits/$1" --jq .tree.sha
}

head=$(gh api "repos/$repository/commits/$commit/pulls" \
    --jq "[.[] | select(.merge_commit_sha == \"$commit\")][0].head.sha // empty") || no "can't read the pull request"
[ -n "$head" ] || no "no pull request made $commit"

pushed=$(tree "$commit") || no "can't read $commit"
requested=$(tree "$head") || no "can't read $head"
[ "$pushed" = "$requested" ] || no "main has other changes than $head"

passed=$(gh api "repos/$repository/actions/workflows/ci.yml/runs?event=pull_request&head_sha=$head&status=success" \
    --jq .total_count) || no "can't read the runs of $head"
[ "$passed" -gt 0 ] || no "no run passed on $head"

echo "a run passed on $head, which has the same files" >&2
echo tested=true
