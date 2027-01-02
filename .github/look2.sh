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
# step 1: the database settings
sed -i -e 's/env(DATABASE_DRIVER): .*/env(DATABASE_DRIVER): pdo_sqlite/' -e 's/env(DATABASE_CHARSET): .*/env(DATABASE_CHARSET): utf8/' -e 's/env(DATABASE_VERSION): .*/env(DATABASE_VERSION): "3.37"/' -e "s/env(SYMFONY_SECRET): .*/env(SYMFONY_SECRET): $(openssl rand -hex 32)/" app/config/parameters.yml
if [ -n "$redis" ]; then printf '    profiler_storage: redis\n' >> app/config/parameters.yml; fi
# the former versions read SQLite only from the environment
case $version in 1.0.0.19|v2.5.0.15) DBE=pdo_sqlite ;; esac
step "settings read, cache:clear" c php bin/console cache:clear || exit 1
step "ezplatform:install $type" c php bin/console ezplatform:install "$type" || exit 1
step "yarn install" c yarn install --non-interactive
ep() { for e in web/assets/ezplatform/build web/assets/app/build; do [ -e $e/entrypoints.json ] && say "$1: $e present" || say "$1: $e MISSING"; done; ls web/assets web/assets/* -d | tr "\n" " "; }
ep "before the theme"
step "site theme" c yarn "build:$env"
ep "after the theme"
[ -e ezpublish_legacy/extension/app ] || ln -s ../../src/AppBundle/ezpublish_legacy/extension/app ezpublish_legacy/extension/app
if [ ! -L ezpublish_legacy/var/site/storage ]; then mkdir -p ezpublish_legacy/var/site; [ -d ezpublish_legacy/var/site/storage ] && mv ezpublish_legacy/var/site/storage ezpublish_legacy/var/site/storage-empty; ln -s ../../../src/AppBundle/ezpublish_legacy/var/site/storage ezpublish_legacy/var/site/storage; fi
[ -e web/bundles/app ] || ln -s ../../src/AppBundle/Resources/public web/bundles/app
db=$(ls var/data_"$env".db); sqlite3 "$db" "update ezuser set email='you@example.com' where login='admin'"; echo "database $db"
step "cache:clear" c php bin/console cache:clear
echo "127.0.0.1 edit.platform.cjw.demo.se7enx.com legacy.platform.cjw.demo.se7enx.com" | sudo tee -a /etc/hosts > /dev/null
sudo python3 "$here/.github/sink.py" "$here/rcpt.txt" > "$here/sink.txt" 2>&1 &
sleep 2
( SE=$env; c php -S 127.0.0.1:8080 -t web web/app.php > ../server.log 2>&1 ) &
for i in $(seq 1 30); do curl -s -o /dev/null http://127.0.0.1:8080/ && break; sleep 1; done
p="$here/.github/look2.py"; t() { while read -r l; do say "$1 ${l#LOOK }"; done; }
python3 $p legacy 2>&1 | t A; python3 $p anon 2>&1 | t A; python3 $p forgot 2>&1 | t A
grep -A1 '"name": "se7enxweb/\(admin-ui-bundle\|legacy-bridge\|exponential\)"' composer.lock | grep -v '^--' | tr -d '\n'; echo
f=$(find vendor -path '*EventListener/SecurityListener.php' | xargs grep -l isAuthPathWithSiteaccess | head -1); say "listener ${f:-none}"
if [ -n "$f" ]; then python3 - "$f" <<'P'
import sys
f=sys.argv[1]; s=open(f).read(); a="        if ($this->isAuthPathWithSiteaccess($pathInfo)) {\n            return;\n        }\n"; assert s.count(a)==1
open(f,"w").write(s.replace(a,a+"\n        // The pages for a forgotten password are made for visitors who cannot sign in.\n        if (preg_match('#^(/[^/]+)?/user/(forgot-password(/login|/migration)?|reset-password/[^/]+)$#', $pathInfo)) {\n            return;\n        }\n"))
P
step "cache:clear" c php bin/console cache:clear; php -l "$f"; python3 $p forgot 2>&1 | t "B with the correction"; fi
if [ ! -e web/assets/ezplatform/build/entrypoints.json ]; then step "yarn ezplatform" c yarn ezplatform; ep "after yarn ezplatform"; python3 $p forgot 2>&1 | t "C after yarn ezplatform"; fi
tail -40 var/logs/"$env"*.log | grep -E 'CRITICAL|ERROR' | cut -c1-400 | tail -8; exit 0
