#!/usr/bin/env bash
# Fills Symfony Flex's recipe cache from the git repositories the recipes live in.
#
#   fill-flex-cache.bash <composer.json> <flex cache directory>
#
# Flex downloads every recipe as a file of its own from raw.githubusercontent.com. When that host answers
# 503, Flex uses the copy in its cache; a fresh runner has none, so Flex prints a warning, applies a
# generated recipe without the configuration files, and the project comes out incomplete. This script puts
# the current state of every recipe endpoint of the project into that cache, one git clone per endpoint.
# Flex still asks the host first; the copy only counts when the host does not answer.
#
# An endpoint that cannot be cloned is reported and left out: Flex then downloads it as usual.
set -euo pipefail

composer_json=${1:?usage: fill-flex-cache.bash <composer.json> <flex cache directory>}
cache=${2:?usage: fill-flex-cache.bash <composer.json> <flex cache directory>}
git_base=${GIT_BASE:-https://github.com}

defaults='["https://raw.githubusercontent.com/symfony/recipes/flex/main/index.json",
           "https://raw.githubusercontent.com/symfony/recipes-contrib/flex/main/index.json"]'

# A single endpoint is followed by the default ones, as in Flex.
endpoints=$(jq -r --argjson defaults "$defaults" '
    (.extra.symfony.endpoint // "flex://defaults")
    | if type == "string" then (if . == "flex://defaults" then [.] else [., "flex://defaults"] end) else . end
    | map(if . == "flex://defaults" then $defaults[] else . end) | unique[]' "$composer_json")

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$cache"

number=0
while IFS= read -r endpoint; do
    # Flex names a cached file after the URL without the host: <repository>/<branch>/<file> for
    # raw.githubusercontent.com, <repository>/<file>?ref=<branch> for the contents API.
    if [[ "$endpoint" =~ ^https://raw\.githubusercontent\.com/([^/]+/[^/]+)/(.+)/index\.json$ ]]; then
        repository=${BASH_REMATCH[1]} branch=${BASH_REMATCH[2]}
        prefix="$repository/$branch/" suffix=""
    elif [[ "$endpoint" =~ ^https://api\.github\.com/repos/([^/]+/[^/]+)/contents/index\.json\?ref=(.+)$ ]]; then
        repository=${BASH_REMATCH[1]} branch=${BASH_REMATCH[2]}
        prefix="$repository/" suffix="?ref=$branch"
    else
        echo "::notice::Flex endpoint ${endpoint} is not a GitHub file; not cached."
        continue
    fi

    number=$((number + 1))
    clone="$work/$number"
    if ! git clone --quiet --depth 1 --branch "$branch" "$git_base/$repository" "$clone"; then
        echo "::warning::Could not clone ${repository} (${branch}); its recipes are not cached."
        continue
    fi

    count=0
    for file in "$clone"/*.json; do
        [[ -f "$file" ]] || continue
        name="$prefix${file##*/}$suffix"
        key=${name//[^a-zA-Z0-9.]/-}
        if [[ ${#key} -gt 140 ]]; then
            key=$(printf '%s' "$name" | md5sum)
            key=${key%% *}
        fi
        { printf '{"body":'; cat "$file"; printf ',"headers":{}}'; } > "$cache/$key"
        count=$((count + 1))
    done
    echo "${repository} (${branch}): ${count} files cached."
done <<< "$endpoints"
