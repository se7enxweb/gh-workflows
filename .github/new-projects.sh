#!/usr/bin/env bash
# Asks Composer, with its security check on, whether new projects of these releases install on this PHP version.
set -u
php=$1 root=$PWD; mkdir -p w; composer --version
say() { echo "@@@ $*"; }
project() { # package, version
    local d=$root/w/${1##*/}-$2 p
    composer create-project -q --no-install --no-scripts --no-plugins "$1" "$d" "$2" || { say "$1 $2|$php|NOT CREATED"; return; }
    cd "$d"; ls composer.lock 2>/dev/null && say "ships a lock file"
    if composer update --dry-run --no-scripts --no-plugins --no-progress --ignore-platform-req='ext-*' > out.txt 2>&1; then say "$1 $2|$php|YES"; grep -E 'http-cache|http-message-bridge|http-foundation|synergy |guzzle' out.txt; else
        say "$1 $2|$php|NO"; cat out.txt
        for p in friendsofsymfony/http-cache friendsofsymfony/http-cache-bundle guzzle/guzzle; do echo "--- advisories of $p"; composer show -a --no-plugins "$p" 2>/dev/null | grep -E '^(versions|name)'; done
        # which top-level requirement is in the way: each one left out alone
        for p in $(php -r 'foreach(json_decode(file_get_contents("composer.json"),true)["require"] as $k=>$c) if(strpos($k,"/")) echo "$k ";'); do
            cp composer.json keep.json; composer remove --no-update --no-plugins -q "$p" >/dev/null 2>&1
            composer update --dry-run --no-scripts --no-plugins --no-progress --ignore-platform-req='ext-*' > less.txt 2>&1 && say "installs without $p"; cp keep.json composer.json
        done
    fi; cd "$root"
}
project se7enxweb/exponential-platform-nexus v2.5.0.14
project se7enxweb/exponential-platform-nexus 1.0.0.18
project se7enxweb/exponential-platform-legacy v2.5.0.16
