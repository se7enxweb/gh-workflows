#!/usr/bin/env bash
# Prints the Composer version a checked-out package gets in a test project.
#
#   BRANCH_ALIAS  the first key of extra.branch-alias in its composer.json (may be empty)
#   LINE          the branch the tested code belongs to: the pull request's base branch, else the pushed branch
#   HEAD_BRANCH   the pull request's head branch, else the pushed branch
#
# A branch alias key wins. Otherwise a numeric line branch gets the version Composer gives that
# branch, so constraints on the line and the Flex recipe slot match: 6.x -> 6.x-dev, 6.0 -> 6.0.x-dev,
# 6.0.x -> 6.0.x-dev. Any other branch gets dev-<head branch>.
set -euo pipefail

if [[ -n "${BRANCH_ALIAS:-}" ]]; then
    printf '%s\n' "$BRANCH_ALIAS"
    exit 0
fi

line=${LINE:-}
head=${HEAD_BRANCH:-$line}

if [[ "$line" =~ ^v?[0-9]+(\.[0-9]+)*\.x$ ]]; then
    printf '%s-dev\n' "${line#v}"
elif [[ "$line" =~ ^v?[0-9]+(\.[0-9]+)+$ ]]; then
    printf '%s.x-dev\n' "${line#v}"
elif [[ -n "$head" ]]; then
    printf 'dev-%s\n' "$head"
else
    echo "checkout-version: no branch alias and no branch name" >&2
    exit 1
fi
