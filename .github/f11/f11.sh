#!/usr/bin/env bash
# Nexus 1.1 with the form controllers in its site bundle: both forms, the pop-up form, refusals, mails.
set -u; here=$PWD; v=$1 own=$2; fail=0; say() { echo "@@@ $v|$*"; }; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 "$@"; }
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then say "$n: ok"; else say "$n: FAILED"; tail -30 "$here/step.txt" | cut -c1-500; fail=1; return 1; fi; }
step "create-project" c composer create-project "se7enxweb/exponential-platform-nexus:$v" nexus || exit 1
cd nexus
printf 'APP_ENV=prod\nSERVER_ENVIRONMENT=dev\nAPP_SECRET=%s\nDATABASE_URL="sqlite:///%%kernel.project_dir%%/var/data_prod.db"\nMESSENGER_TRANSPORT_DSN=sync://\nMAILER_DSN=smtp://127.0.0.1:25\nMAIL_FROM=sender@example.com\nMAIL_TO=setting@example.com\n' "$(openssl rand -hex 32)" > .env.local
sed -i -e "s/collected_info_sender: .*/collected_info_sender: '%env(MAIL_FROM)%'/" -e "s/collected_info_recipient: .*/collected_info_recipient: '%env(MAIL_TO)%'/" config/app/server/dev/app.yaml
curl -fsSL -o data/sqlite/media_data.sql "https://raw.githubusercontent.com/se7enxweb/exponential-platform-nexus/$own/data/sqlite/media_data.sql" || { say "data FAILED"; exit 1; }
# the project has a composer.lock; the change belongs to the version after 2.1.5.6
step "site bundle 2.1.5.6" c composer update se7enxweb/site-bundle --no-interaction || exit 1
step "exponential:install" c php bin/console exponential:install exponential-media --no-interaction || exit 1
step "yarn install" c yarn install --non-interactive; step "site theme" c yarn build:prod; step "cache:clear" c php bin/console cache:clear || exit 1
say "installed: $(c composer show 2>/dev/null | grep -E '^se7enxweb/(site-bundle|information-collection-bundle|synergy|ezplatform-site-api) ' | awk '{print $1" "$2}' | tr '\n' ',')"
dump() { c php bin/console debug:router --format=json > "$here/r-$1.json" 2>/dev/null; c php bin/console debug:container --format=json > "$here/c-$1.json" 2>/dev/null; }
dump before
SB=vendor/se7enxweb/site-bundle; IC=vendor/se7enxweb/information-collection-bundle
\cp -a $SB "$here/sb0"; \cp -a $IC "$here/ic0"
\cp -rf "$here/.github/f11/bundle/." $SB/bundle/; \cp -rf "$here/.github/f11/ic/." $IC/;
# only here: Symfony logs exceptions but no PHP errors, so write both to a file and hand them on unchanged
K=$(find vendor -path "*HttpKernel/HttpKernel.php" -not -path "*/Tests/*" | head -1); python3 - "$K" "$here/thrown.txt" <<'EOF'
import sys
p,o=sys.argv[1:]; s=open(p).read(); a="        } catch (\\Exception $e) {\n"; assert a in s and s.index(a)>s.index("function handle("),"HttpKernel"
s=s.replace(a,"        } catch (\\Throwable $e) {\n            for ($x = $e; $x; $x = $x->getPrevious()) { @file_put_contents('%s', get_class($x).': '.$x->getMessage().' at '.basename($x->getFile()).':'.$x->getLine().\"\\n\", FILE_APPEND); }\n            if (!$e instanceof \\Exception) { throw $e; }\n" % o,1); open(p,"w").write(s)
EOF
php -l "$K" | grep -q "^No syntax" && say "trial writes what is thrown" || { say "HttpKernel FAILED"; exit 1; }
 c composer dump-autoload > /dev/null 2>&1
step "cache:clear with the change" c php bin/console cache:clear || exit 1
say "German text: $(c php bin/console debug:translation de --domain=netgen_information_collection_form 2>&1 | grep -c 'Ihre Datei')"
dump after; python3 "$here/.github/f11/diff.py" "$here" templates config > ../t.txt 2>&1 || fail=1; while read -r l; do say "$l"; done < ../t.txt
sudo python3 "$here/.github/f11/sink3.py" "$here/rcpt.txt" > "$here/sink.txt" 2>&1 &
c php -S 127.0.0.1:8080 -t public public/index.php > ../server.log 2>&1 &
sleep 4
t() { python3 "$here/.github/f11/f11.py" "$1" var/data_prod.db "$here/rcpt.txt" > ../t.txt 2>&1 || fail=1; while read -r l; do say "$1: $l"; done < ../t.txt; }
clr() { c php bin/console cache:clear > /dev/null 2>&1; c php bin/console cache:pool:clear cache.app > /dev/null 2>&1; }
t forms; t refuse; t more; t file; t rules
G=config/app/packages/netgen_information_collection.yaml; sed -i '/attachments:/{n;s/true/false/}' $G; grep -A1 attachments: $G | tr -s ' ' | tr '\n' ' '; clr; t file-off; sed -i '/attachments:/{n;s/false/true/}' $G; clr
# one of the two bundles as published, then both
put() { \cp -a "$1" "$2.new" && mv "$2" "$here/gone-$RANDOM$RANDOM" && mv "$2.new" "$2"; }
\cp -a $SB "$here/sb1"; \cp -a $IC "$here/ic1"
for w in "both-published sb0 ic0" "new-form-bundle-only sb0 ic1" "new-site-bundle-only sb1 ic0"; do set -- $w; put "$here/$2" $SB; put "$here/$3" $IC; c composer dump-autoload > /dev/null 2>&1; step "$1: cache:clear" c php bin/console cache:clear; clr; python3 "$here/.github/f11/f11.py" old var/data_prod.db "$here/rcpt.txt" > ../t.txt 2>&1 || fail=1; while read -r l; do say "$1: $l"; done < ../t.txt; done
put "$here/sb1" $SB; put "$here/ic1" $IC; c composer dump-autoload > /dev/null 2>&1
q() { sqlite3 -separator ' ' var/data_prod.db "$1"; }
say "values of a form without a recipient: $(q "update ezcontentobject_attribute set data_text='',sort_key_string='' where contentclassattribute_id in (select id from ezcontentclass_attribute where identifier='recipient'); select changes()") rows emptied"
clr; t setting
sed -i 's/^MAIL_TO=.*/MAIL_TO=/' .env.local; clr; t none; t file-none
sed -i -e 's/^MAIL_TO=.*/MAIL_TO=setting@example.com/' -e 's/^MAILER_DSN=.*/MAILER_DSN=smtp:\/\/127.0.0.1:1/' .env.local; clr; t none-server; t file-server
say "log: $(grep -hoE 'InformationCollection action [^"]{0,170}' var/log/*.log 2>/dev/null | sort | uniq -c | tr '\n' '|')"
for l in ../server.log var/log/*.log; do grep -hE '"level_name":"(CRITICAL|ERROR|ALERT)|PHP Fatal' $l 2>/dev/null | grep -v NotFoundHttpException | sed -E 's/[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+/(address)/g' | cut -c1-900 | sed -E 's/"datetime".*//' | sort | uniq -c | sort -rn | head -6 | while read -r x; do say "errors in $(basename $l): $x"; done; done
grep -v NotFoundHttpException "$here/thrown.txt" 2>/dev/null | sed -E 's/[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+/(address)/g; s/[0-9]{3,}/N/g' | cut -c1-400 | sort | uniq -c | sort -rn | head -12 | while read -r x; do say "thrown: $x"; done
[ $fail = 0 ] && say "ALL OK" || { say "NOT OK"; tail -20 ../server.log | cut -c1-300; }; exit $fail
