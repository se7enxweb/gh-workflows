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
DB=${5:-sqlite}
sed -i -e 's/env(DATABASE_DRIVER): .*/env(DATABASE_DRIVER): pdo_sqlite/' -e 's/env(DATABASE_CHARSET): .*/env(DATABASE_CHARSET): utf8/' -e 's/env(DATABASE_VERSION): .*/env(DATABASE_VERSION): "3.37"/' -e "s/env(SYMFONY_SECRET): .*/env(SYMFONY_SECRET): $(openssl rand -hex 32)/" app/config/parameters.yml
if [ -n "$redis" ]; then printf '    profiler_storage: redis\n' >> app/config/parameters.yml; fi
# the former versions read SQLite only from the environment
case $version in 1.0.0.19|v2.5.0.15) DBE=pdo_sqlite ;; esac
step "settings read, cache:clear" c php bin/console cache:clear || exit 1
if [ "$DB" != sqlite ]; then
    case $DB in mysql) V="DRIVER=pdo_mysql HOST=127.0.0.1 PORT=3307 NAME=nexus USER=nexus PASSWORD=nexus CHARSET=utf8mb4 COLLATION=utf8mb4_unicode_520_ci VERSION=8.0" ;; *) V="DRIVER=pdo_pgsql HOST=127.0.0.1 PORT=5433 NAME=nexus USER=nexus PASSWORD=nexus CHARSET=utf8 VERSION=17" ;; esac
    for x in $V; do sed -i "s|^    env(DATABASE_${x%%=*}): .*|    env(DATABASE_${x%%=*}): '${x#*=}'|" app/config/parameters.yml; done
    step "settings for $DB, cache:clear" c php bin/console cache:clear || exit 1
fi
q() { case $DB in sqlite) sqlite3 -separator ' ' "var/data_$env.db" "$1" ;; mysql) docker exec mysql mysql -N -unexus -pnexus nexus -e "$1" 2>/dev/null ;; *) docker exec postgresql psql -At -F' ' -U nexus -c "$1" nexus ;; esac; }
step "ezplatform:install $type" c php bin/console ezplatform:install "$type" || exit 1
F="contentobject_id in (196,1390) and data_type_string in ('ezemail','ezstring','eztext')"
say "$DB: form fields with an address $(q "select count(*) from ezcontentobject_attribute where $F and data_text like '%@%'"), of them not you@example.com $(q "select count(*) from ezcontentobject_attribute where $F and data_text like '%@%' and (data_text<>'you@example.com' or sort_key_string<>'you@example.com')")"
U="$(q "select count(*) from ezuser where email<>'' and email not like '%example.%'")"; say "$DB: accounts $(q "select count(*) from ezuser"), without an example address $U"; [ "$U" = 0 ] || fail=1
[ "$(q "select count(*) from ezcontentobject_attribute where $F and data_text like '%@%' and (data_text<>'you@example.com' or sort_key_string<>'you@example.com')")" = 0 ] || fail=1
step "yarn install" c yarn install --non-interactive; step "site theme" c yarn "build:$env"
[ -e web/bundles/app ] || ln -s ../../src/AppBundle/Resources/public web/bundles/app
sudo python3 "$here/.github/sink2.py" "$here/rcpt.txt" > "$here/sink.txt" 2>&1 &
sleep 2
sed -i "/^parameters:/a\\    env(COLLECTED_INFO_SENDER): 'sender@example.com'\n    env(COLLECTED_INFO_RECIPIENT): 'setting@example.com'\n    env(MAILER_HOST): '127.0.0.1'" app/config/parameters.yml
sed -i "s/^    disable_delivery: true/    disable_delivery: false\n    sender_address: 'sender@example.com'/" app/config/config.yml
( SE=$env; c php -S 127.0.0.1:8080 -t web web/app.php > ../server.log 2>&1 ) &
t() { local rc; "$@" > ../t.txt 2>&1; rc=$?; while read -r l; do say "$DB: $CASE: ${l#LOOK }"; done < ../t.txt; [ $rc = 0 ] || fail=1; }
run() { CASE=$1 want=$2; c php bin/console cache:clear > ../step.txt 2>&1 || say "cache:clear FAILED"; c php bin/console cache:pool:clear cache.app > /dev/null 2>&1; sudo truncate -s0 "$here/rcpt.txt"; sudo rm -f "$here/rcpt.txt.mail"; before=$(q "select count(*) from ezinfocollection"); l0=$(cat var/logs/*.log 2>/dev/null | grep -c 'no value for field recipient')
    t python3 "$here/.github/post.py"; c php bin/console swiftmailer:spool:send > ../step.txt 2>&1; sleep 2
    got=$(sort "$here/rcpt.txt" | uniq -c | awk '{$1=$1;print}' | tr '\n' ';'); logs=$(( $(cat var/logs/*.log 2>/dev/null | grep -c 'no value for field recipient') - l0 ))
    say "$DB: $CASE: entries stored $(( $(q "select count(*) from ezinfocollection") - before )), recipients: ${got:-none}, Cc or Bcc lines $(sed '/^\r*$/q' "$here/rcpt.txt.mail" 2>/dev/null | grep -ciE '^b?cc:'), lines in the log $logs"
    python3 "$here/.github/body.py" "$here/rcpt.txt.mail" > ../b.txt 2>&1 || fail=1; while read -r l; do say "$DB: $CASE: $l"; done < ../b.txt
    [ "$got" = "$want" ] || { say "$DB: $CASE: FAILED, expected ${want:-none}"; fail=1; }; }
W="contentobject_id in (196,1390) and contentclassattribute_id in (646,1386)"; S="contentobject_id=196 and contentclassattribute_id=643"
say "$DB: empty subjects of the second form: $(q "select count(*) from ezcontentobject_attribute where $S and data_text=''")"
# the candidate's log handler, sent along until it is in the candidate itself
\cp -f "$here/.github/config_prod.yml" app/config/config_prod.yml
# 1. the bundle as published, the subject filled in the demo data
q "update ezcontentobject_attribute set data_text='Form test',sort_key_string='form test' where $S"; run "published bundle, subject in the data" "2 you@example.com;"
# 2. the corrected bundle and an empty subject
q "update ezcontentobject_attribute set data_text='',sort_key_string='' where $S"
d=$(dirname "$(find vendor -path '*bundle/Action/EmailAction.php' | head -1)")/..; say "bundle: ${d%%/bundle/*}"
for f in Action/EmailAction Factory/EmailDataFactory Factory/AutoResponderDataFactory; do curl -fsSL -o "$d/$f.php" "https://raw.githubusercontent.com/se7enxweb/NetgenInformationCollectionBundle/f8b675c0636c18accfc2ad4524850627347fa381/bundle/$f.php" || { say "download FAILED"; fail=1; }; done
run "corrected bundle, empty subject" "2 you@example.com;"; say "$DB: subjects: $(python3 -c "
import email,email.policy,re,sys
for p in re.split(r'(?m)^(?=Message-ID:)',open(sys.argv[1],errors='replace').read())[1:]: print(email.message_from_string(p,policy=email.policy.default)['subject'],end='; ')" "$here/rcpt.txt.mail" 2>&1 | tail -1 | cut -c1-200)"
say "$DB: entries per form: $(q "select contentobject_id,count(*) from ezinfocollection group by contentobject_id" | tr '\n' ';')"
q "update ezcontentobject_attribute set data_text='own@example.com',sort_key_string='own@example.com' where $W"; run "recipient of its own in the form" "2 own@example.com;"
q "update ezcontentobject_attribute set data_text='',sort_key_string='' where $W"; run "no recipient in the form" "2 setting@example.com;"
sed -i "s/env(COLLECTED_INFO_RECIPIENT): .*/env(COLLECTED_INFO_RECIPIENT): ''/" app/config/parameters.yml; run "no recipient anywhere" ""; grep -q 'answer 5' ../t.txt && { say "error page FAILED"; fail=1; }; [ "$logs" = 2 ] || { say "log lines $logs, expected 2 FAILED"; fail=1; }
E=var/logs/${env}_errors.log; say "$DB: lines in ${E##*/}: $(sed -E 's/^\[[^]]*\] //;s/[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+/(address)/g' $E 2>/dev/null | cut -c1-170 | sort | uniq -c | tr -s ' ' | tr '\n' '|')"
z() { for f in $E var/logs/$env.log; do echo -n "${f##*/} $(cat $f 2>/dev/null | wc -c) bytes; "; done; }
say "$DB: log before 50 unknown addresses: $(z)"; for k in $(seq 1 50); do curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/no-such-address-$k; done | sort | uniq -c > ../n.txt; say "$DB: answers$(tr -s ' ' < ../n.txt | tr '\n' ';')"; say "$DB: log after 50 unknown addresses: $(z)"
b=$(cat $E 2>/dev/null | wc -c); curl -s -o /dev/null http://127.0.0.1:8080/no-such-address-x; [ "$(cat $E | wc -c)" = "$b" ] || { say "errors log grew FAILED"; fail=1; }
[ $fail = 0 ] && say "$DB: ALL OK" || { say "$DB: NOT OK"; tail -40 ../server.log | cut -c1-300; cat var/logs/*.log | grep -E 'CRITICAL|ERROR' | tail -6 | cut -c1-400; }; exit $fail
