#!/usr/bin/env bash
# Finds the requirement that stops a new project, with Composer's security check on.
set -u
php=$1 root=$PWD; mkdir -p w
ask() { local n=$1; shift; if "$@" > out.txt 2>&1; then echo "@@@ $n|$php|YES"; else echo "@@@ $n|$php|NO"; cat out.txt; fi; }
up="composer update --dry-run --no-scripts --no-plugins --no-progress --ignore-platform-req=ext-*"
for v in v2.5.0.14 1.0.0.18; do
    d=$root/w/$v; composer create-project -q --no-install --no-scripts --no-plugins se7enxweb/exponential-platform-nexus "$d" "$v"; cd "$d"; cp composer.json all.json
    composer remove -q --no-update --no-plugins php-http/httplug-bundle php-http/curl-client; ask "$v without httplug-bundle and curl-client" $up
    composer remove -q --no-update --no-plugins sentry/sentry-symfony; ask "$v without httplug-bundle, curl-client and sentry-symfony" $up
    cp all.json composer.json; cd "$root"
done
# the same without anything else of the project
for p in php-http/httplug-bundle:^1.20 sentry/sentry-symfony:^4.4; do d=$root/w/$(echo $p | tr '/:^' '___'); mkdir -p "$d"; cd "$d"; composer init -q --name=local/project
    composer config minimum-stability dev; composer config prefer-stable true; ask "$p with options-resolver 3.4" composer require --dry-run --no-progress "$p" 'symfony/options-resolver:~3.4.49'; cd "$root"; done
d=$root/w/legacy; composer create-project -q --no-install --no-scripts --no-plugins se7enxweb/exponential-platform-legacy "$d" v2.5.0.16; cd "$d"; ask "Platform Legacy v2.5.0.16" $up
