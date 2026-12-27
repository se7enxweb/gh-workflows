#!/usr/bin/env bats

SCRIPT="$BATS_TEST_DIRNAME/../actions/exponential-browser-tests/fill-flex-cache.bash"

setup() {
    export GIT_BASE="$BATS_TEST_TMPDIR/remote"
    CACHE="$BATS_TEST_TMPDIR/cache/flex"
    recipes_repository acme/recipes master vendor.package.1.0
    recipes_repository symfony/recipes flex/main symfony.flex.2.4
    recipes_repository symfony/recipes-contrib flex/main contrib.bundle.1.0
}

# recipes_repository <repository> <branch> <recipe>
recipes_repository() {
    local dir="$GIT_BASE/$1"
    mkdir -p "$dir"
    git -C "$dir" init --quiet
    git -C "$dir" checkout --quiet -b "$2"
    echo '{"recipes":{}}' > "$dir/index.json"
    echo "{\"manifests\":{\"$3\":{}}}" > "$dir/$3.json"
    git -C "$dir" add index.json "$3.json"
    git -C "$dir" -c user.name=test -c user.email=test@example.com commit --quiet -m recipes
}

project() {
    printf '{"extra":{"symfony":{"endpoint":%s}}}' "$1" > "$BATS_TEST_TMPDIR/composer.json"
    run bash "$SCRIPT" "$BATS_TEST_TMPDIR/composer.json" "$CACHE"
}

@test "caches a raw endpoint and the default ones under the names Flex reads" {
    project '["https://raw.githubusercontent.com/acme/recipes/master/index.json","flex://defaults"]'
    [ "$status" -eq 0 ]
    [ -f "$CACHE/acme-recipes-master-index.json" ]
    [ "$(jq -r '.body.manifests | keys[0]' "$CACHE/acme-recipes-master-vendor.package.1.0.json")" = vendor.package.1.0 ]
    [ "$(jq -c .headers "$CACHE/acme-recipes-master-index.json")" = '{}' ]
    [ -f "$CACHE/symfony-recipes-flex-main-symfony.flex.2.4.json" ]
    [ -f "$CACHE/symfony-recipes-contrib-flex-main-contrib.bundle.1.0.json" ]
}

@test "caches a contents API endpoint under the name with the branch" {
    project '["https://api.github.com/repos/acme/recipes/contents/index.json?ref=master"]'
    [ "$status" -eq 0 ]
    [ -f "$CACHE/acme-recipes-index.json-ref-master" ]
    [ -f "$CACHE/acme-recipes-vendor.package.1.0.json-ref-master" ]
    [ ! -e "$CACHE/symfony-recipes-flex-main-index.json" ]
}

@test "a single endpoint and a missing one include the default endpoints" {
    project '"https://raw.githubusercontent.com/acme/recipes/master/index.json"'
    [ "$status" -eq 0 ]
    [ -f "$CACHE/acme-recipes-master-index.json" ]
    [ -f "$CACHE/symfony-recipes-flex-main-index.json" ]
    rm -r "$CACHE"
    project null
    [ "$status" -eq 0 ]
    [ -f "$CACHE/symfony-recipes-flex-main-index.json" ]
}

@test "a repository that cannot be cloned is reported and does not stop the others" {
    project '["https://raw.githubusercontent.com/acme/missing/master/index.json","flex://defaults"]'
    [ "$status" -eq 0 ]
    [[ "$output" == *"::warning::Could not clone acme/missing (master)"* ]]
    [ -f "$CACHE/symfony-recipes-flex-main-index.json" ]
}
