#!/usr/bin/env bash
# Asks Composer, with its security check on: does the bundle install in a project of one's own, and do the templates take the new jwt line?
set -u
php=$1 root=$PWD; mkdir -p w
show() { grep -E 'Locking (se7enxweb/(twig|jwt|exponential-platform-custom-tags-bundle|ezplatform-richtext|fieldtype-richtext)|twig/twig|lcobucci/jwt|lexik/jwt)' out.txt; }
own() { # name, requirements
    local d=$root/w/$RANDOM n=$1; shift; mkdir "$d"; cd "$d"; composer init -q --name=local/project --stability=stable
    if composer require --dry-run --no-progress --no-plugins --no-scripts --ignore-platform-req='ext-*' "$@" > out.txt 2>&1; then echo "@@@ $n|$php|YES"; show; else echo "@@@ $n|$php|NO"; cut -c1-900 out.txt | head -60; fi; cd "$root"
}
c=se7enxweb/exponential-platform-custom-tags-bundle t='se7enxweb/twig:^2.16.9 || ^3.11.9' j='se7enxweb/jwt:^3.4.7 || ^4.3.2' h='se7enxweb/friendsofsymfony-http-cache:^2.17.1.1' f='se7enxweb/flysystem:^2.5.2'
own "bundle ^3.0 with twig, jwt, http-cache" "$c:^3.0" "$t" "$j" "$h"
if [ "$php" != 7.3 ]; then
    own "bundle ^4.0 with twig, jwt, flysystem" "$c:^4.0" "$t" "$j" "$f"
    own "bundle ^4.0 with twig, jwt, http-cache, flysystem" "$c:^4.0" "$t" "$j" "$h" "$f"
fi
exit 0
