#!/usr/bin/env bash
# Asks Composer, with its security check on, whether new projects of the templates install on this PHP version.
set -u
php=$1 root=$PWD; mkdir -p w
up="composer update --no-scripts --no-plugins --no-progress --ignore-platform-req=ext-*"
created() { local d=$root/w/$RANDOM; composer create-project -q --no-install --no-scripts --no-plugins "se7enxweb/$1" "$d" "$2" && cd "$d"; }
ask() { # name, "install" for a real installation without scripts
    if $up --dry-run > out.txt 2>&1; then echo "@@@ $1|$php|YES"; grep -E 'Locking (se7enxweb/(client-common|synergy|twig|jwt|exponential-platform-custom-tags-bundle|friendsofsymfony|psr)|php-http|sentry|symfony/options|friendsofsymfony|twig/twig|lcobucci)' out.txt
        if [ "${2:-}" = install ]; then if $up > real.txt 2>&1; then echo "@@@ $1 installed|$php|YES $(grep -c 'Extracting archive' real.txt) packages"; else echo "@@@ $1 installed|$php|NO"; tail -40 real.txt; fi; rm -rf vendor; fi
    else echo "@@@ $1|$php|NO"; cat out.txt; fi
    cd "$root"
}
commit() { local d=$root/w/$RANDOM; git init -q "$d"; cd "$d"; git fetch -q --depth 1 https://github.com/se7enxweb/$1 "$2" && git checkout -q FETCH_HEAD; }
case $php in 8.0|8.2|8.3)
    commit exponential-platform-nexus bc37c70dccfde9ebed87bfc096750419285e673a; ask "Nexus 2.5 branch master bc37c70d" install
    commit exponential-platform-nexus f4fd3b4cfd5894fb169021053b902c524c550925; ask "Nexus 1.0 branch 1.0.0.x f4fd3b4c" install
    for v in v2.5.0.14 1.0.0.18; do
        created exponential-platform-nexus $v; composer require -q --no-update --no-plugins 'se7enxweb/client-common:^2.7.5.1'; ask "Nexus $v with client-common" install
        created exponential-platform-nexus $v; composer remove -q --no-update --no-plugins php-http/httplug-bundle sentry/sentry-symfony; ask "Nexus $v without HTTPlug and Sentry bundles"
    done
    created exponential-platform-legacy v2.5.0.16; ask "Platform Legacy v2.5.0.16";; esac
case $php in 8.0|8.5) created exponential-platform-legacy v3.3.44.24; ask "Platform Legacy v3.3.44.24"; created exponential-platform-nexus v1.1.0.22; ask "Nexus v1.1.0.22";; esac
case $php in 7.4|8.5) created exponential-platform-legacy v4.6.23.18; ask "Platform Legacy v4.6.23.18";; esac
case $php in 8.2|8.5) created exponential-platform-nexus v1.2.0.18; ask "Nexus v1.2.0.18";; esac
