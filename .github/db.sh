#!/usr/bin/env bash
# A new project as a customer makes it: the two lines of the book, then the steps of the guide. No variable of the workflow,
# of setup-php or of GitHub reaches a command.
set -u
version=$1 env=$2 type=$3 redis=${4:-}
fail=0; say() { echo "@@@ $version|$env${redis:+ $redis}|$(php -r 'echo PHP_MAJOR_VERSION,".",PHP_MINOR_VERSION;')|$*"; }
c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 ${SE:+SYMFONY_ENV=$SE} ${DBE:+DATABASE_DRIVER=$DBE} "$@"; }
DBE=
SE=; [ "$env" = prod ] && SE=prod
here=$PWD; rm -f ~/.config/composer/auth.json ~/.composer/auth.json
{ [ "$env" = prod ] && echo 'export SYMFONY_ENV=prod'; echo 'export DISABLE_V8_COMPILE_CACHE=1 NODE_OPTIONS=--openssl-legacy-provider'; echo "composer create-project se7enxweb/exponential-platform-nexus:$version nexus"; } > note.sh
cat note.sh; echo "node $(node --version), $(composer --version 2>/dev/null)"
start=$SECONDS; env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 bash -e note.sh > out.txt 2>&1 < /dev/null; rc=$?
say "create-project ends with $rc after $((SECONDS-start)) s"; grep -v 'is abandoned' out.txt | grep -E '^> |DONE|returned with|error occurred|advisories' | cut -c1-160
[ $rc = 0 ] || { grep -v 'is abandoned' out.txt | tail -50 | cut -c1-500; exit 1; }
cd nexus; git -C . status >/dev/null 2>&1; echo "commit: $(php -r '$l=json_decode(file_get_contents("composer.json"));echo $l->name;')"
step() { local n=$1; shift; if "$@" > ../step.txt 2>&1 < /dev/null; then say "$n: ok"; else say "$n: FAILED"; tail -40 ../step.txt | cut -c1-500; fail=1; return 1; fi; }
KIND=$6
# step 1: the database settings
DB=${5:-sqlite}
sed -i -e 's/env(DATABASE_DRIVER): .*/env(DATABASE_DRIVER): pdo_sqlite/' -e 's/env(DATABASE_CHARSET): .*/env(DATABASE_CHARSET): utf8/' -e 's/env(DATABASE_VERSION): .*/env(DATABASE_VERSION): "3.37"/' -e "s/env(SYMFONY_SECRET): .*/env(SYMFONY_SECRET): $(openssl rand -hex 32)/" app/config/parameters.yml
if [ -n "$redis" ]; then printf '    profiler_storage: redis\n' >> app/config/parameters.yml; fi
# the former versions read SQLite only from the environment
case $version in 1.0.0.19|v2.5.0.15) DBE=pdo_sqlite ;; esac
step "settings read, cache:clear" c php bin/console cache:clear || exit 1
if [ "$DB" != sqlite ]; then
    case $DB in mariadb) V="DRIVER=pdo_mysql HOST=127.0.0.1 PORT=3307 NAME=nexus USER=nexus PASSWORD=nexus CHARSET=utf8mb4 COLLATION=utf8mb4_unicode_520_ci VERSION=mariadb-10.11.0" ;; mysql) V="DRIVER=pdo_mysql HOST=127.0.0.1 PORT=3307 NAME=nexus USER=nexus PASSWORD=nexus CHARSET=utf8mb4 COLLATION=utf8mb4_unicode_520_ci VERSION=8.0" ;; *) V="DRIVER=pdo_pgsql HOST=127.0.0.1 PORT=5433 NAME=nexus USER=nexus PASSWORD=nexus CHARSET=utf8 VERSION=17" ;; esac
    for x in $V; do sed -i "s|^    env(DATABASE_${x%%=*}): .*|    env(DATABASE_${x%%=*}): '${x#*=}'|" app/config/parameters.yml; done
    step "settings for $DB, cache:clear" c php bin/console cache:clear || exit 1
fi
q() { case $DB in mariadb) docker exec mysql mariadb -N -unexus -pnexus nexus -e "$1" 2>/dev/null ;; sqlite) sqlite3 -separator ' ' "var/data_$env.db" "$1" ;; mysql) docker exec mysql mysql -N -unexus -pnexus nexus -e "$1" 2>/dev/null ;; *) docker exec postgresql psql -At -F' ' -U nexus -c "$1" nexus ;; esac; }
if [ "$KIND" = new ]; then # the installer as prepared for the candidates
    case $version in *2.5*) f=src/AppBundle/Installer/CjwExponentialMediaInstaller.php; s=25 ;; *) f=src/AppBundle/Installer/ExponentialCjwInstaller.php; s=10 ;; esac
    \cp -f "$here/.github/inst$s.php" $f; php -l $f | head -1; step "cache:clear" c php bin/console cache:clear
fi
say "$DB: kernel $(grep -A12 '"name": "se7enxweb/exponential",' composer.lock | grep -E '"(version|reference)"' | head -2 | cut -d'"' -f4 | cut -c1-12 | tr '\n' ' ')"
if c php bin/console ezplatform:install "$type" > ../install.txt 2>&1 < /dev/null; then say "$DB: ezplatform:install: ok"; grep -E 'Executing .* dbupdate' ../install.txt | sed -E 's#from .*/update/#from update/#' | while read -r l; do say "$DB: $l"; done; else say "$DB: ezplatform:install FAILED"; tail -30 ../install.txt | cut -c1-500; exit 1; fi
if [ "$KIND" = new ]; then n=$( { q "select data_text from ezcontentobject_attribute where data_text like '%@%'"; q "select url from ezurl where url like 'mailto:%'"; q "select email from ezuser"; } | python3 "$here/.github/adr.py"); say "$DB: $n"; case $n in *": 0") ;; *) [[ $version = *2.5* && $DB = m* ]] && fail=1 ;; esac; fi
step "yarn install" c yarn install --non-interactive; step "site theme" c yarn "build:$env"; step "yarn ezplatform" c yarn ezplatform
[ -e ezpublish_legacy/extension/app ] || ln -s ../../src/AppBundle/ezpublish_legacy/extension/app ezpublish_legacy/extension/app
if [ ! -L ezpublish_legacy/var/site/storage ]; then mkdir -p ezpublish_legacy/var/site; [ -d ezpublish_legacy/var/site/storage ] && mv ezpublish_legacy/var/site/storage ezpublish_legacy/var/site/storage-empty; ln -s ../../../src/AppBundle/ezpublish_legacy/var/site/storage ezpublish_legacy/var/site/storage; fi
[ -e web/bundles/app ] || ln -s ../../src/AppBundle/Resources/public web/bundles/app
step "cache:clear" c php bin/console cache:clear
echo "127.0.0.1 nga.platform.cjw.demo.se7enx.com edit.platform.cjw.demo.se7enx.com legacy.platform.cjw.demo.se7enx.com" | sudo tee -a /etc/hosts > /dev/null
( SE=$env; c php -S 127.0.0.1:8080 -t web web/app.php > ../server.log 2>&1 ) &
for i in $(seq 1 30); do curl -s -o /dev/null http://127.0.0.1:8080/ && break; sleep 1; done
pages() { python3 "$here/.github/nga.py" > ../t.txt 2>&1; prc=$?; while read -r l; do say "$DB: $1: $l"; done < ../t.txt; cat var/logs/$env*.log 2>/dev/null | grep -oE 'Unknown column[^"]{0,60}|no such column[^"]{0,60}|column "?[a-z_.]+"? does not exist|no such table[^"]{0,60}|Base table[^"]{0,120}' | sort | uniq -c | head -5; }
up() { c php bin/console ezpublish:legacy:script bin/php/upgradedatabase.php "$@" > ../up.txt 2>&1 < /dev/null; say "$DB: upgradedatabase.php $* ends with $?"; grep -iE 'pending|missing|summary|nothing|steps' ../up.txt | sed -E 's/\x1b\[[0-9;]*m//g' | tail -12 | cut -c1-260; }
if [ "$KIND" = new ]; then pages "new project"; [ $prc = 0 ] || fail=1; up; tail -25 ../up.txt | cut -c1-300
else pages "as published"; say "$DB: pages as published end with $prc"; up; tail -40 ../up.txt | cut -c1-300; up --apply; tail -40 ../up.txt | cut -c1-300; step "cache:clear" c php bin/console cache:clear; c php bin/console cache:pool:clear cache.app > /dev/null 2>&1; pages "after the upgrade command"; [ $prc = 0 ] || fail=1; fi
[ $fail = 0 ] && say "$DB: ALL OK" || { say "$DB: NOT OK"; cat var/logs/*.log | grep -E 'CRITICAL|ERROR' | tail -8 | sed -E 's/[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+/(address)/g' | cut -c1-500; }; exit $fail
