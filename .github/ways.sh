#!/usr/bin/env bash
# One new project, then every database the book names, set once in app/config/parameters.yml and once in the environment.
# Each way: settings, cache:clear, demo content, pages, sign-in, mail form, profiler (dev). A red way does not stop the others.
set -u
version=$1 env=$2 type=$3 redis=${4:-without}; here=$PWD; total=0
say() { echo "@@@ $version|$env|redis extension $redis|$*"; }
V=(); SE=; [ "$env" = prod ] && SE=prod
c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 ${SE:+SYMFONY_ENV=$SE} "${V[@]}" "$@"; }
rm -f ~/.config/composer/auth.json ~/.composer/auth.json
echo "redis extension: $(php -r 'echo phpversion("redis") ?: "none";')"
{ [ "$env" = prod ] && echo 'export SYMFONY_ENV=prod'; echo 'export DISABLE_V8_COMPILE_CACHE=1 NODE_OPTIONS=--openssl-legacy-provider'; echo "composer create-project se7enxweb/exponential-platform-nexus:$version nexus"; } > note.sh; cat note.sh
env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 bash -e note.sh > out.txt 2>&1 < /dev/null; rc=$?; say "create-project ends with $rc"
[ $rc = 0 ] || { grep -vE 'abandoned|Installing|%' out.txt | tail -50 | cut -c1-400; exit 1; }
cd nexus
step() { local n=$1; shift; if "$@" > ../step.txt 2>&1 < /dev/null; then return 0; fi; say "$w: $n: FAILED"; grep -v '^ *$' ../step.txt | tail -25 | cut -c1-400; return 1; }
w=assets; step "yarn install" c yarn install --non-interactive; step "site theme" c yarn "build:$env" || exit 1
[ -e ezpublish_legacy/extension/app ] || ln -s ../../src/AppBundle/ezpublish_legacy/extension/app ezpublish_legacy/extension/app
if [ ! -L ezpublish_legacy/var/site/storage ]; then mkdir -p ezpublish_legacy/var/site; [ -d ezpublish_legacy/var/site/storage ] && mv ezpublish_legacy/var/site/storage ezpublish_legacy/var/site/storage-empty; ln -s ../../../src/AppBundle/ezpublish_legacy/var/site/storage ezpublish_legacy/var/site/storage; fi
[ -e web/bundles/app ] || ln -s ../../src/AppBundle/Resources/public web/bundles/app
sed -i "s/env(SYMFONY_SECRET): .*/env(SYMFONY_SECRET): $(openssl rand -hex 32)/" app/config/parameters.yml; cp app/config/parameters.yml ../shipped.yml
echo "127.0.0.1 edit.platform.cjw.demo.se7enx.com legacy.platform.cjw.demo.se7enx.com" | sudo tee -a /etc/hosts > /dev/null
# the databases, created like the book says
docker run -d --name mysql -p 3307:3306 -e MYSQL_ROOT_PASSWORD=root mysql:8.0 > /dev/null; docker run -d --name mariadb -p 3308:3306 -e MARIADB_ROOT_PASSWORD=root mariadb:10.11 > /dev/null; docker run -d --name postgresql -p 5433:5432 -e POSTGRES_PASSWORD=root postgres:17 > /dev/null
sleep 45
for d in nexus_file nexus_environment; do
    for s in mysql mariadb; do docker exec -i $s $s -uroot -proot -e "CREATE DATABASE $d CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci; CREATE USER IF NOT EXISTS 'nexus'@'%' IDENTIFIED BY 'nexus'; GRANT ALL PRIVILEGES ON $d.* TO 'nexus'@'%';" 2>&1 | grep -v Warning; done
done
docker exec postgresql psql -U postgres -qc "CREATE USER nexus WITH PASSWORD 'nexus'"
for d in nexus_file nexus_environment; do docker exec postgresql psql -U postgres -qc "CREATE DATABASE $d OWNER nexus ENCODING 'UTF8'"; done
for db in sqlite mysql mariadb postgresql; do for how in file environment; do
    w="$db, $how"; V=(); cp ../shipped.yml app/config/parameters.yml; bad=0
    case $db in
        sqlite) S="DRIVER=pdo_sqlite CHARSET=utf8 VERSION=3.37"; [ -f "var/data_$env.db" ] && mv "var/data_$env.db" "../former-$how.db" ;;
        mysql) S="DRIVER=pdo_mysql HOST=127.0.0.1 PORT=3307 NAME=nexus_$how USER=nexus PASSWORD=nexus CHARSET=utf8mb4 COLLATION=utf8mb4_unicode_520_ci VERSION=8.0" ;;
        mariadb) S="DRIVER=pdo_mysql HOST=127.0.0.1 PORT=3308 NAME=nexus_$how USER=nexus PASSWORD=nexus CHARSET=utf8mb4 COLLATION=utf8mb4_unicode_520_ci VERSION=mariadb-10.11.0" ;;
        postgresql) S="DRIVER=pdo_pgsql HOST=127.0.0.1 PORT=5433 NAME=nexus_$how USER=nexus PASSWORD=nexus CHARSET=utf8 VERSION=17" ;;
    esac
    for x in $S; do
        if [ $how = file ]; then
            k=${x%%=*} v=${x#*=}; grep -q "^    env(DATABASE_$k):" app/config/parameters.yml || { say "$w: parameters.yml has no env(DATABASE_$k)"; bad=1; }
            sed -i "s|^    env(DATABASE_$k): .*|    env(DATABASE_$k): '$v'|" app/config/parameters.yml
        else V+=("DATABASE_$x"); fi
    done
    step "cache:clear" c php bin/console cache:clear && step "ezplatform:install $type" c php -d memory_limit=-1 bin/console ezplatform:install "$type" && step "cache:clear after it" c php bin/console cache:clear && step "caches of the kernel" c php bin/console ezpublish:legacy:script bin/php/ezcache.php --clear-all --allow-root-user || bad=1
    if [ $bad = 0 ]; then
        q="UPDATE ezuser SET email='you@example.com' WHERE login='admin'"
        case $db in sqlite) sqlite3 "var/data_$env.db" "$q" ;; mysql|mariadb) docker exec $db $db -unexus -pnexus -e "$q" nexus_$how 2>&1 | grep -v Warning ;; *) docker exec postgresql psql -U nexus -qc "$q" nexus_$how ;; esac
        SEo=$SE; SE=$env; c php -S 127.0.0.1:8080 -t web web/app.php > ../server.log 2>&1 & p=$!; SE=$SEo
        for i in $(seq 1 30); do curl -s -o /dev/null http://127.0.0.1:8080/ && break; sleep 1; done
        python3 "$here/.github/visit.py" "$env" > ../visit.txt 2>&1 || bad=1
        grep -vE ': ok' ../visit.txt | grep -v '^form sent' | while read -r l; do say "$w: $l"; done; echo "$w: $(grep -c ': ok' ../visit.txt) checks ok"
        pkill -f '127.0.0.1:8080' ; sleep 1
    fi
    if [ $bad = 0 ]; then say "$w: ALL OK, $(grep -c ': ok' ../visit.txt) checks"; else say "$w: NOT OK"; total=1; tail -5 ../server.log 2>/dev/null | cut -c1-400; grep -E 'CRITICAL' var/logs/"$env"*.log 2>/dev/null | tail -3 | cut -c1-500; fi
    : > ../server.log; for f in var/logs/"$env"*.log; do [ -f "$f" ] && : > "$f"; done
done; done
exit $total
