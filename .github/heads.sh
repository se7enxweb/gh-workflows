#!/usr/bin/env bash
# Asks Composer, with its security check on, whether our own packages let the test jobs of these lines install.
set -u
php=$1 root=$PWD; mkdir -p w
ask() { local n=$1; shift; if "$@" > out.txt 2>&1; then echo "@@@ $n|$php|YES"; grep -E 'Locking (se7enxweb/(twig|jwt|synergy)|twig/twig|lcobucci/jwt|ibexa/core|symfony/symfony) ' out.txt; else echo "@@@ $n|$php|NO"; cut -c1-700 out.txt | head -40; fi; }
libs() { # branch, symfony version
    mkdir -p "$root/w/l$1"; cd "$root/w/l$1"; composer init -q --name=local/deps
    ask "custom-tags $1 with our twig" composer require --dry-run --no-progress "symfony/yaml:$2" "symfony/console:$2" "symfony/config:$2" "symfony/dependency-injection:$2" "symfony/http-kernel:$2" "symfony/translation:$2" 'se7enxweb/twig:^2.16.9 || ^3.11.9'; cd "$root"
}
line() { # repository, branch, packages
    local d=$root/w/$1-$2 r=$1 b=$2; shift 2; git clone -q --depth 1 --branch "$b" "https://github.com/se7enxweb/$r.git" "$d"; cd "$d"; echo "head $r $b $(git rev-parse HEAD)"
    composer require --dev --no-update --no-plugins -q "$@" || echo "@@@ not entered"
    ask "$r $b with $*" composer update --dry-run --no-scripts --no-plugins --no-progress; cd "$root"
}
j='se7enxweb/jwt:^4.3.2' t='se7enxweb/twig:^3.11.9'
case $php in
    7.3) libs 3.x ^5.4 ;;
    7.4|8.0) libs 3.x ^5.4; libs 4.x ^5.4 ;;
    8.1) for b in 6.1 6.2; do line ibexa-site-api $b "$j"; done; line ibexa-search-extra 3.6 "$j" ;;
    8.2) line ibexa-site-api 6.1 "$j"; line ibexa-site-api 6.2 "$j"; line ibexa-search-extra 3.6 "$j" ;;
esac
exit 0
