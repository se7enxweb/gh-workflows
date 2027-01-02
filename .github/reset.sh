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
step "site theme" c yarn "build:$env"
[ -e ezpublish_legacy/extension/app ] || ln -s ../../src/AppBundle/ezpublish_legacy/extension/app ezpublish_legacy/extension/app
if [ ! -L ezpublish_legacy/var/site/storage ]; then mkdir -p ezpublish_legacy/var/site; [ -d ezpublish_legacy/var/site/storage ] && mv ezpublish_legacy/var/site/storage ezpublish_legacy/var/site/storage-empty; ln -s ../../../src/AppBundle/ezpublish_legacy/var/site/storage ezpublish_legacy/var/site/storage; fi
[ -e web/bundles/app ] || ln -s ../../src/AppBundle/Resources/public web/bundles/app
db=$(ls var/data_"$env".db); sqlite3 "$db" "update ezuser set email='you@example.com' where login='admin'"; echo "database $db"
step "cache:clear" c php bin/console cache:clear
echo "127.0.0.1 edit.platform.cjw.demo.se7enx.com legacy.platform.cjw.demo.se7enx.com" | sudo tee -a /etc/hosts > /dev/null
sudo python3 "$here/.github/sink2.py" "$here/rcpt.txt" > "$here/sink.txt" 2>&1 &
sleep 2
( SE=$env; c php -S 127.0.0.1:8080 -t web web/app.php > ../server.log 2>&1 ) &
for i in $(seq 1 30); do curl -s -o /dev/null http://127.0.0.1:8080/ && break; sleep 1; done
f=vendor/se7enxweb/admin-ui-bundle/bundle/EventListener/SecurityListener.php
t() { local rc; "$@" > ../t.txt 2>&1; rc=$?; while read -r l; do say "${l#LOOK }"; done < ../t.txt; [ $rc = 0 ] || fail=1; }
\cp -f "$here/.github/SL-2.x.php" "$f"; step "cache:clear with the correction" c php bin/console cache:clear
for e in dev prod; do SE=$e; say "as shipped, $e: transport $(c php bin/console debug:container --parameter=swiftmailer.mailer.default.transport.name --format=json 2>/dev/null | tr -d '\n ')"; done
waiting() { ls var/logs/mail 2>/dev/null | grep -c message; }
c php bin/console swiftmailer:email:send --from=me@example.com --to=old@example.com --subject=Old --body=Old > /dev/null 2>&1; say "as shipped, $env: mails stored while delivery is off: $(waiting)"
step "step 1 of the note: spool sent with delivery off" c php bin/console swiftmailer:spool:send; sleep 2; say "then stored: $(waiting), mails that left: $(wc -l < "$here/rcpt.txt")"; [ "$(waiting)" = 0 ] && [ "$(wc -l < "$here/rcpt.txt")" = 0 ] || fail=1
sudo rm -f "$here/rcpt.txt.mail"; sudo truncate -s0 "$here/rcpt.txt"
# exactly the steps of the release note, with the mail server of this machine
grep -q '^parameters:' app/config/parameters.yml || { say "no parameters: line"; exit 1; }
sed -i "/^parameters:/a\\    env(COLLECTED_INFO_SENDER): 'sender@example.com'\n    env(COLLECTED_INFO_RECIPIENT): 'forms@example.com'\n    env(MAILER_HOST): '127.0.0.1'" app/config/parameters.yml
sed -i "s/^    disable_delivery: true/    disable_delivery: false\n    sender_address: 'sender@example.com'/" app/config/config.yml
say "lines of the note: $(grep -cE "COLLECTED_INFO_(SENDER|RECIPIENT)|MAILER_HOST" app/config/parameters.yml) of 3 and $(grep -cE "^    (disable_delivery: false|sender_address: )" app/config/config.yml) of 2"
SE=dev; say "delivery on, dev: transport $(c php bin/console debug:container --parameter=swiftmailer.mailer.default.transport.name --format=json 2>/dev/null | tr -d '\n '), preset addresses: $(c php bin/console debug:container --parameter=swiftmailer.mailer.default.delivery_addresses --format=json 2>/dev/null | grep -c @)"; SE=$env
step "delivery switched on, cache:clear" c php bin/console cache:clear
t python3 "$here/.github/reset2.py" ask "$here/rcpt.txt.mail"; say "mails before the spool is sent: $(wc -l < "$here/rcpt.txt"), waiting in var/logs/mail: $(waiting)"; step "spool sent" c php bin/console swiftmailer:spool:send; sleep 2; say "mails: $(wc -l < "$here/rcpt.txt"), from the address of the note: $(grep -c "^From: .*sender@example.com" "$here/rcpt.txt.mail")"; grep -q "^From: .*sender@example.com" "$here/rcpt.txt.mail" || fail=1; say "mails to the old address: $(grep -c old@example.com "$here/rcpt.txt")"
t python3 "$here/.github/reset2.py" use "$here/rcpt.txt.mail"
[ $fail = 0 ] && say "ALL OK" || { say "NOT OK"; tail -30 var/logs/"$env"*.log | grep -E 'CRITICAL|ERROR' | cut -c1-400; }; exit $fail
