#!/usr/bin/env bash
# Asks Composer whether one more requirement lets new projects install, with its security check on.
set -u
php=$1 root=$PWD; mkdir -p w
up="composer update --dry-run --no-scripts --no-plugins --no-progress --ignore-platform-req=ext-*"
for v in v2.5.0.14 1.0.0.18; do
    d=$root/w/$v; composer create-project -q --no-install --no-scripts --no-plugins se7enxweb/exponential-platform-nexus "$d" "$v"; cd "$d"
    composer require -q --no-update --no-plugins 'se7enxweb/client-common:~2.7.5.1' || echo "@@@ not entered"
    if $up > out.txt 2>&1; then echo "@@@ $v with client-common ~2.7.5.1|$php|YES"; else echo "@@@ $v with client-common ~2.7.5.1|$php|NO"; fi
    grep -vE '^(Loading|Updating)' out.txt | head -700; cd "$root"
done
