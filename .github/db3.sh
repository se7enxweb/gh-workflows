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
[ "$DB" = sqlite ] && case $version in 1.0.0.19|v2.5.0.15) DBE=pdo_sqlite ;; esac
step "settings read, cache:clear" c php bin/console cache:clear || exit 1
if [ "$DB" != sqlite ]; then
    case $DB in mariadb) V="DRIVER=pdo_mysql HOST=127.0.0.1 PORT=3307 NAME=nexus USER=nexus PASSWORD=nexus CHARSET=utf8mb4 COLLATION=utf8mb4_unicode_520_ci VERSION=mariadb-10.11.0" ;; mysql) V="DRIVER=pdo_mysql HOST=127.0.0.1 PORT=3307 NAME=nexus USER=nexus PASSWORD=nexus CHARSET=utf8mb4 COLLATION=utf8mb4_unicode_520_ci VERSION=8.0" ;; *) V="DRIVER=pdo_pgsql HOST=127.0.0.1 PORT=5433 NAME=nexus USER=nexus PASSWORD=nexus CHARSET=utf8 VERSION=17" ;; esac
    for x in $V; do sed -i "s|^    env(DATABASE_${x%%=*}): .*|    env(DATABASE_${x%%=*}): '${x#*=}'|" app/config/parameters.yml; done
    step "settings for $DB, cache:clear" c php bin/console cache:clear || exit 1
fi
q() { case $DB in mariadb) docker exec mysql mariadb -N -unexus -pnexus nexus -e "$1" 2>/dev/null ;; sqlite) sqlite3 -separator ' ' "var/data_$env.db" "$1" ;; mysql) docker exec mysql mysql -N -unexus -pnexus nexus -e "$1" 2>/dev/null ;; *) docker exec postgresql psql -At -F' ' -U nexus -c "$1" nexus ;; esac; }
if [ "$KIND" = new ]; then # the installer as prepared for the candidates
    case $version in *2.5*) f=src/AppBundle/Installer/CjwExponentialMediaInstaller.php; s=25 ;; *) f=src/AppBundle/Installer/ExponentialCjwInstaller.php; s=10 ;; esac
    \cp -f "$here/.github/inst$s.php" $f; \cp -f "$here/.github/serv$s.yml" src/AppBundle/Resources/config/services.yml; php -l $f | head -1; step "cache:clear" c php bin/console cache:clear
fi
# the database that the kernel and the Platform really use, asked from their own connections
which() { \cp -f "$here/.github/whichdb.php" ezpublish_legacy/bin/php/whichdb.php; local k p ok=1
    k=$(c php bin/console ezpublish:legacy:script bin/php/whichdb.php 2>&1 | grep -a '^KERNELDB' | cut -c10-120); p=$(c php bin/console doctrine:query:sql "select $([ "$DB" = sqlite ] && echo sqlite_version || echo version)() as v" 2>&1 | grep -aoE '(PostgreSQL )?[0-9]+\.[0-9]+[0-9A-Za-z.:~+-]*' | head -1)
    say "$DB: $1: the kernel uses: ${k:-no answer}; the Platform uses: ${p:-no answer}"
    case $DB in sqlite) [[ $k = *SQLite* && $p = 3.* ]] || ok=0 ;; mariadb) [[ $k = *MariaDB* && $p = *MariaDB* ]] || ok=0 ;; mysql) [[ $k = *' 8.0.'* && $k != *MariaDB* && $p = 8.0.* ]] || ok=0 ;; *) [[ $k = *'PostgreSQL 17'* && $p = 'PostgreSQL 17'* ]] || ok=0 ;; esac
    [ $ok = 1 ] || { say "$DB: $1: NOT the expected database, stop"; c php bin/console ezpublish:legacy:script bin/php/whichdb.php 2>&1 | tail -5 | cut -c1-300; exit 1; }; }
say "$DB: kernel $(grep -A12 '"name": "se7enxweb/exponential",' composer.lock | grep -E '"(version|reference)"' | head -2 | cut -d'"' -f4 | cut -c1-12 | tr '\n' ' ')"
if c php bin/console ezplatform:install "$type" > ../install.txt 2>&1 < /dev/null; then say "$DB: ezplatform:install: ok"; grep -E 'Updating the tables|steps applied|WARNING: these names|^  (table|column) ' ../install.txt | while read -r l; do say "$DB: $l"; done; else say "$DB: ezplatform:install FAILED"; tail -30 ../install.txt | cut -c1-500; exit 1; fi
if [ "$KIND" = new ]; then n=$( { q "select data_text from ezcontentobject_attribute where data_text like '%@%'"; q "select url from ezurl where url like 'mailto:%'"; q "select email from ezuser"; } | python3 "$here/.github/adr.py"); say "$DB: $n"; case $n in *": 0") ;; *) [[ $version = *2.5* && $DB = m* ]] && fail=1 ;; esac; fi
cmp() { case $DB in sqlite) for x in $(q ".tables"); do q "select '$x '||name||' '||type from pragma_table_info('$x')"; done ;; postgresql) q "select table_name,column_name,data_type||coalesce('('||character_maximum_length||')','') from information_schema.columns where table_schema='public'" ;; *) q "select table_name,column_name,column_type from information_schema.columns where table_schema=database()" ;; esac > ../cat.txt; php "$here/.github/cmp.php" ezpublish_legacy/share/db_schema.dba ../cat.txt > ../cmp.txt 2>&1; crc=$?; while read -r l; do say "$DB: $1: $l"; done < ../cmp.txt; [ $crc = 0 ] || fail=1; }
rows() { for x in ezcontentobject ezorder_status ezuser ezsite_data exp_migration; do printf '%s %s ' $x "$(q "select count(*) from $x")"; done; }
again() { local n=$1 want=$2; if c php bin/console ezplatform:install "$type" ${3:-} > ../again.txt 2>&1 < /dev/null; then r=ok; else r=stopped; fi; say "$DB: $n: $r (wanted $want)"; grep -E 'already exists|Updating the tables|steps applied|WARNING: these names|Please report|^ *(table|column) |could not|Exception|SQLSTATE' ../again.txt | sed 's/  */ /g' | cut -c1-220 | sort | uniq -c | head -8 | while read -r l; do say "$DB: $n: $l"; done; [ $r = $want ] || [ $want = any ] || fail=1; }
# the warning names it, and nothing but the warning stands at the end of the output
last() { if grep -q "^  $2\$" ../again.txt && grep -v '^ *$' ../again.txt | sed -n '/WARNING: these names/,$p' | sed 1d | grep -vE '^  (table|column) ' | wc -l | grep -qx 1 && grep -v '^ *$' ../again.txt | tail -1 | grep -q 'The installation itself is complete'; then say "$DB: $1: the warning names it, at the very end"; else say "$DB: $1: no warning at the end"; grep -v '^ *$' ../again.txt | tail -12 | cut -c1-200; fail=1; fi; }
wipe() { case $DB in sqlite) rm -f "var/data_$env.db" ;; postgresql) docker exec postgresql psql -q -U nexus -c 'drop schema public cascade; create schema public' nexus > /dev/null 2>&1 ;; mysql) docker exec mysql mysql -uroot -proot -e 'drop database nexus; create database nexus character set utf8mb4 collate utf8mb4_unicode_520_ci' 2>/dev/null ;; mariadb) docker exec mysql mariadb -uroot -proot -e 'drop database nexus; create database nexus character set utf8mb4 collate utf8mb4_unicode_520_ci' ;; esac; }
dump() { case $DB in sqlite) sqlite3 "var/data_$env.db" .dump ;; postgresql) docker exec postgresql pg_dump -U nexus nexus ;; mysql) docker exec mysql mysqldump --no-tablespaces -unexus -pnexus nexus 2>/dev/null ;; mariadb) docker exec mysql mariadb-dump -unexus -pnexus nexus ;; esac; }
load() { case $DB in sqlite) sqlite3 "var/data_$env.db" ;; postgresql) docker exec -i postgresql psql -q -U nexus nexus ;; mysql) docker exec -i mysql mysql -unexus -pnexus nexus ;; mariadb) docker exec -i mysql mariadb -unexus -pnexus nexus ;; esac > ../load.txt 2>&1; }
if [ "$KIND" = new ]; then
    cmp "after the installation"; say "$DB: rows $(rows)"; dump > ../full.sql
    # a second run on the same database; the 1.0 line has no DROP TABLE for SQLite and PostgreSQL, as published
    case $version$DB in *1.0.0.20sqlite|*1.0.0.20postgresql) again "second run" any ;; *) again "second run" ok ;; esac
    cmp "after the second run"; say "$DB: rows $(rows)"
    # a later kernel whose clean schema has the change already: the tables are there before the installation of the demo
    case $version in *1.0*) sed -i '/function importSchema(): void/{n;s/{/{ return;/}' $f; \cp -f $f ../inst.keep ;; esac
    case $DB in mysql) docker exec mysql mysqldump --no-tablespaces --no-data -unexus -pnexus nexus 2>/dev/null > ../empty.sql ;; mariadb) docker exec mysql mariadb-dump --no-data -unexus -pnexus nexus > ../empty.sql ;; esac
    wipe
    case $DB in sqlite) { sqlite3 :memory: ".read ../full.sql" .schema 2>/dev/null; } | grep -vE '_fts_(data|idx|docsize|config|content)|sqlite_sequence' | load ;; postgresql) sed '/^COPY /,/^\\\.$/d' ../full.sql | load ;; *) load < ../empty.sql ;; esac
    say "$DB: tables before the demo: $(case $DB in sqlite) q ".tables" | wc -w ;; postgresql) q "select count(*) from information_schema.tables where table_schema='public'" ;; *) q "select count(*) from information_schema.tables where table_schema=database()" ;; esac)"
    again "schema has the change already" ok; cmp "schema has the change already"; say "$DB: rows $(rows)"
    # a table of the same name in another form must stop the installation
    wipe; case $version in *1.0*) git -C "$here" show HEAD:.github/inst10.php > $f ;; esac
    q "create table expbookmark_folder (id integer not null primary key)" > /dev/null 2>&1
    again "a table in another form" ok; last "a table in another form" "column expbookmark_folder.name"
    # a name no upgrade step brings: a warning, and the installation ends well
    wipe; \cp -f ezpublish_legacy/share/db_schema.dba ../dba.keep
    printf '%s\n' '<?php $f=$argv[1]; $t=rtrim(file_get_contents($f)); if (substr($t,-2)==="?>") { $t=substr($t,0,-2); } file_put_contents($f, $t."\n\$schema[\"ezorder\"][\"fields\"][\"trial_column\"]=[\"length\"=>11,\"type\"=>\"int\",\"default\"=>0];\n");' > ../addname.php; php ../addname.php ezpublish_legacy/share/db_schema.dba; php -l ezpublish_legacy/share/db_schema.dba | head -1
    again "a name no step brings" ok; last "a name no step brings" "column ezorder.trial_column"
    wipe; again "the same with --no-interaction" ok --no-interaction; last "the same with --no-interaction" "column ezorder.trial_column"
    \cp -f ../dba.keep ezpublish_legacy/share/db_schema.dba
    # back to the database of the first installation
    wipe; load < ../full.sql; cmp "first installation again"
fi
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
if [ "$KIND" = head ]; then
    got=$(grep -aoE 'exponential-platform-nexus \(dev-release-[0-9.]+ [0-9a-f]{7,40}\)' ../out.txt | head -1 | grep -oE '[0-9a-f]{7,40}\)' | tr -d ')'); say "$DB: Composer installed commit ${got:-unknown}, wanted $HEADSHA"; [ -n "$got" ] && [ "${HEADSHA#"$got"}" != "$HEADSHA" ] || { say "$DB: NOT the wanted commit"; fail=1; }
    which "untouched head, no upgrade command"; cmp "untouched head, no upgrade command"; say "$DB: rows $(rows)"; pages "untouched head, no upgrade command"; [ $prc = 0 ] || fail=1
elif [ "$KIND" = new ]; then which "new project"; pages "new project"; [ $prc = 0 ] || fail=1; up; tail -25 ../up.txt | cut -c1-300
else which "before the first page"; say "$DB: rows $(rows)"; [ "$(q "select count(*) from ezcontentobject")" -gt 100 ] || { say "$DB: the demo is not in this database"; fail=1; }; pages "as published"; say "$DB: pages as published end with $prc"; up; tail -40 ../up.txt | cut -c1-300; up --apply; tail -40 ../up.txt | cut -c1-300; which "after the upgrade command"; cmp "after the upgrade command"; say "$DB: rows $(rows)"; up --apply; up; step "cache:clear" c php bin/console cache:clear; c php bin/console cache:pool:clear cache.app > /dev/null 2>&1; pages "after the upgrade command"; [ $prc = 0 ] || fail=1; fi
[ $fail = 0 ] && say "$DB: ALL OK" || { say "$DB: NOT OK"; cat var/logs/*.log | grep -E 'CRITICAL|ERROR' | tail -8 | sed -E 's/[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+/(address)/g' | cut -c1-500; }; exit $fail
