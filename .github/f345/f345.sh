#!/usr/bin/env bash
# A new project of a line with its demo: the forms as published, then with the corrected form bundle.
set -u; here=$PWD; v=$1 l=$2 ics=$3 sbs=$4; fail=0; say() { echo "@@@ $v|$*"; }; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 "$@"; }
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then say "$n: ok"; else say "$n: FAILED"; tail -30 "$here/step.txt" | cut -c1-400; fail=1; return 1; fi; }
ns=; [ $l = 3 ] || ns=--no-scripts
step "create-project" c composer create-project $ns "se7enxweb/exponential-platform-nexus:$v" nexus || exit 1
cd nexus
printf 'APP_ENV=prod\nSERVER_ENVIRONMENT=dev\nAPP_SECRET=%s\nDATABASE_URL="sqlite:///%%kernel.project_dir%%/var/data_prod.db"\nMESSENGER_TRANSPORT_DSN=sync://\nMAILER_DSN=smtp://127.0.0.1:1\nMAIL_FROM=sender@example.com\nMAIL_TO=setting@example.com\n' "$(openssl rand -hex 32)" > .env.local
sed -i -e "s/collected_info_sender: .*/collected_info_sender: '%env(MAIL_FROM)%'/" -e "s/collected_info_recipient: .*/collected_info_recipient: '%env(MAIL_TO)%'/" config/app/server/dev/app.yaml
if [ $v = v6.0.0.5 ]; then mv vendor/netgen/media-site-data vendor/se7enxweb/media-site-data 2>/dev/null; fi
[ -n "$ns" ] && { step "legacy links" c php bin/install-legacy-links; step "legacy assets" c php bin/console ezpublish:legacy:assets_install --symlink --relative --force public; }
step "exponential:install" c php bin/console exponential:install exponential-media --no-interaction || exit 1
[ -n "$ns" ] && { step "assets:install" c php bin/console assets:install --symlink --relative public; step "legacy extensions" c php bin/console ezpublish:legacybundles:install_extensions --relative; step "ngsite:symlink:project" c php bin/console ngsite:symlink:project; step "legacy autoloads" c php bin/console ezpublish:legacy:script bin/php/ezpgenerateautoloads.php; }
step "yarn install" c yarn install --non-interactive; step "site theme" c yarn build:prod; step "cache:clear" c php bin/console cache:clear || exit 1
say "installed: $(c composer show 2>/dev/null | grep -E '^se7enxweb/(site-bundle|information-collection-bundle|synergy) ' | awk '{print $1" "$2}' | tr '\n' ',')"
# the demo's own addresses are replaced, so that every mail of the trial goes to an example
say "recipients: $(python3 - var/data_prod.db <<'E'
import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); n=c.execute("select 1 from sqlite_master where name='ibexa_content_field'").fetchall()
f,d,a=("ibexa_content_field","ibexa_content_type_field_definition","content_type_field_definition_id") if n else ("ezcontentobject_attribute","ezcontentclass_attribute","contentclassattribute_id")
r=0
for i,m in(("recipient","you@example.com"),("sender","sender@example.com"),("cc",""),("bcc","")): r+=c.execute(f"update {f} set data_text=?,sort_key_string=? where {a} in(select id from {d} where identifier=? and data_type_string in('ezemail','ibexa_email'))",(m,m,i)).rowcount
c.commit(); print(r,"rows","new names" if n else "")
E
)"
IC=vendor/se7enxweb/information-collection-bundle; SB=vendor/se7enxweb/site-bundle
sudo python3 "$here/.github/f11/sink3.py" "$here/rcpt.txt" > "$here/sink.txt" 2>&1 &
c php -S 127.0.0.1:8080 -t public public/index.php > ../server.log 2>&1 &
sleep 4; touch "$here/rcpt.txt" 2>/dev/null
t() { python3 "$here/.github/f345/f345.py" "$1" var/data_prod.db "$here/rcpt.txt" > ../t.txt 2>&1 || { [ "${2:-}" = expected ] || fail=1; }; while read -r x; do say "${3:-$1}: $x"; done < ../t.txt; }
clr() { c php bin/console cache:clear > "$here/step.txt" 2>&1 || { say "cache:clear FAILED"; tail -15 "$here/step.txt"; fail=1; }; c php bin/console cache:pool:clear cache.app > /dev/null 2>&1; }
dsn() { sed -i "s#^MAILER_DSN=.*#MAILER_DSN=smtp://127.0.0.1:$1#" .env.local; clr; }
K=$(find vendor -path "*HttpKernel/HttpKernel.php" -not -path "*/Tests/*" | head -1); [ -n "$K" ] || K=$(find vendor -path "*/http-kernel/HttpKernel.php" | head -1)
python3 "$here/.github/f345/thrown.py" "$K" "$here/thrown.txt"; php -l "$K" | grep -q "^No syntax" && say "trial writes what is thrown" || { say "HttpKernel FAILED"; exit 1; }
clr; t one-down expected published-server-down; dsn 25; t one expected published
whole() { mkdir -p "$here/src/$1"; curl -fsSL "https://codeload.github.com/se7enxweb/$1/tar.gz/$2" | tar -xz --strip-components=1 -C "$here/src/$1" && rsync -a --delete "$here/src/$1/" "$3/" && say "$1 $2: $(find "$3" -type f | wc -l) files" || { say "$1 $2 FAILED"; exit 1; }; }
whole NetgenInformationCollectionBundle "$ics" $IC; whole site-bundle "$sbs" $SB; f=$SB/bundle/Controller/InfoCollection/ProxyFormHandler.php
grep -q getInvalidFields $f || { say "site bundle without the change FAILED"; exit 1; }
mkdir -p config/packages/prod; printf 'monolog:\n    handlers:\n        trial_info:\n            type: stream\n            path: "%%kernel.logs_dir%%/trial_info.log"\n            level: info\n            channels: ["app"]\n' > config/packages/prod/zz_trial.yaml; php -l $f > /dev/null || fail=1
c composer dump-autoload --no-scripts > /dev/null 2>&1; step "cache:clear with the change" c php bin/console cache:clear || { tail -qn 5 var/log/*.log | grep -v Deprecated | cut -c1-900; c php -d display_errors=1 bin/console about 2>&1 | grep -v Deprecated | tail -20 | cut -c1-600; exit 1; }; clr
t one; t file; t rules
G=config/app/packages/netgen_information_collection.yaml; sed -i '/attachments:/{n;s/true/false/}' $G; clr; t file-off; sed -i '/attachments:/{n;s/false/true/}' $G
dsn 1; t one-down; t file-server; dsn 25
say "log: $(grep -hoE 'InformationCollection action [^"]{0,170}' var/log/*.log 2>/dev/null | sed -E 's/[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+/(address)/g' | sort | uniq -c | tr '\n' '|')"
for x in ../server.log var/log/*.log; do grep -hE '"level_name":"(CRITICAL|ERROR|ALERT)|PHP Fatal|\.(CRITICAL|ERROR):' $x 2>/dev/null | grep -v NotFoundHttpException | sed -E 's/[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+/(address)/g; s/^\[[^]]*\]//' | cut -c1-500 | sed -E 's/"datetime".*//' | sort | uniq -c | sort -rn | head -6 | while read -r y; do say "errors in $(basename $x): $y"; done; done
N=$(grep -h 'A form was not accepted' var/log/trial_info.log | wc -l); say "lines about refused forms: $N, with something the visitor typed: $(grep -h 'A form was not accepted' var/log/trial_info.log | sed -E 's/^\[[^]]*\]//; s/"datetime".*//' | grep -cE 'Trial|visitor@|not-an-address|"abc"|99|12345|big\.pdf')"; [ "$N" -gt 5 ] || fail=1
grep -h 'A form was not accepted' var/log/trial_info.log | sed -E 's/^\[[^]]*\]//; s/"datetime".*//' | sort | uniq -c | head -8 | while read -r y; do say "refused: $y"; done
grep -v NotFoundHttpException "$here/thrown.txt" 2>/dev/null | sed -E 's/[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+/(address)/g; s#/home/runner/[^ ]*/vendor/##g' | cut -c1-900 | sort | uniq -c | sort -rn | head -8 | while read -r y; do say "thrown: $y"; done
[ $fail = 0 ] && say "ALL OK" || { say "NOT OK"; tail -12 ../server.log | cut -c1-300; }; exit $fail
