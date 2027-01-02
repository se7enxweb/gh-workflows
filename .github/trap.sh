#!/usr/bin/env bash
# Finds which setting decides whether a new project installs, and what helps a project that stopped.
version=$1 case=$2
printf 'export DISABLE_V8_COMPILE_CACHE=1 NODE_OPTIONS=--openssl-legacy-provider\ncomposer create-project se7enxweb/exponential-platform-nexus:%s nexus\n' "$version" > note.sh
env | grep -E '^(SYMFONY|DATABASE|COMPOSER|APP_|CI=)' | sort
sql() { export DATABASE_DRIVER=pdo_sqlite DATABASE_CHARSET=utf8 DATABASE_VERSION=3.37; }
case $case in prod) export SYMFONY_ENV=prod ;; debug) export SYMFONY_DEBUG=0 ;; database) sql ;; esac
run() { local n=$1; shift; "$@" > out.txt 2>&1 < /dev/null; local rc=$?; echo "@@@ $version|$case|$n|ends with $rc"; grep -vE 'abandoned' out.txt | grep -E '^> |DONE|returned with|predis|error occurred' | cut -c1-200; [ $rc = 0 ] || grep -v abandoned out.txt | tail -35 | cut -c1-400; }
run create bash -e note.sh
. <(head -1 note.sh); cd nexus || exit 1
composer show predis/predis 2>/dev/null | head -4
case $case in
    after-prod) export SYMFONY_ENV=prod; run "follow-up: SYMFONY_ENV=prod composer install" composer install ;;
    after-fix) php ../.github/trap.php; echo "change ends with $?"; git diff --stat 2>/dev/null; run "follow-up: changed configuration, composer install" composer install ;;
esac
find web/assets -name entrypoints.json -not -path '*/node_modules/*' -exec ls -l {} + 2>/dev/null
exit 0
