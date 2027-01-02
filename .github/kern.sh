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
printf '#!/bin/sh\n{ cat; echo; echo =====END; } >> %s/kernel-mail.txt\n' "$here" > "$here/sm.sh"; chmod +x "$here/sm.sh"; : > "$here/kernel-mail.txt"
sudo python3 "$here/.github/sink2.py" "$here/rcpt.txt" > "$here/sink.txt" 2>&1 &
sleep 2
( SE=$env; c php -d sendmail_path="$here/sm.sh" -S 127.0.0.1:8080 -t web web/app.php > ../server.log 2>&1 ) &
for i in $(seq 1 30); do curl -s -o /dev/null http://127.0.0.1:8080/ && break; sleep 1; done
t() { local rc; "$@" > ../t.txt 2>&1; rc=$?; while read -r l; do say "${l#LOOK }"; done < ../t.txt; [ $rc = 0 ] || fail=1; }
count() { grep -c '^=====END' "$here/kernel-mail.txt"; }
x=ezpublish_legacy; say "override folder: $(readlink $x/settings/override || echo no link), site.ini there: $(ls $x/settings/override/ 2>/dev/null | grep -c '^site.ini')"
say "files with an active Transport line: $(grep -rlE '^Transport=' $x/settings $x/extension/*/settings $(readlink -f $x/settings/override) src/AppBundle/ezpublish_legacy src/*/ 2>/dev/null | sort -u | tr '\n' ' ')"
say "code outside the kernel that names MailSettings: $(grep -rlE 'MailSettings' vendor/se7enxweb vendor/netgen src app/config --include='*.php' --include='*.yml' --include='*.yaml' 2>/dev/null | grep -v '/doc/' | head -12 | tr '\n' ' ')"
printf '<?php\n$i=eZINI::instance();foreach(array("Transport","TransportServer","TransportPort","SendmailOptions") as $n){$v=$i->hasVariable("MailSettings",$n)?$i->variable("MailSettings",$n):"(none)";echo "INI $n=",is_array($v)?implode(" ",$v):$v,"\\n";}foreach(array("AdminEmail","EmailSender") as $n)echo "INI $n: ",$i->variable("MailSettings",$n)==""?"empty":"set","\\n";\n' > $x/bin/php/x_mail.php
c php bin/console ezpublish:legacy:script bin/php/x_mail.php --siteaccess=legacy_admin > ../x.txt 2>&1; grep -q '^INI ' ../x.txt || tail -5 ../x.txt; grep '^INI ' ../x.txt | while read -r l; do say "effective: $l"; done
t python3 "$here/.github/kern.py"; sleep 2; say "delivery off: kernel mails by sendmail $(count), by SMTP $(wc -l < "$here/rcpt.txt")"
say "header names of the mail: $(sed '/^\r*$/q' "$here/rcpt.txt.mail" "$here/kernel-mail.txt" 2>/dev/null | grep -oE '^[A-Za-z-]+:' | sort -u | tr '\n' ' ') $(grep -hiE '^(User-Agent|X-Mailer):' "$here/rcpt.txt.mail" "$here/kernel-mail.txt" 2>/dev/null | head -2 | tr '\n' ' ')"
[ $(( $(count) + $(wc -l < "$here/rcpt.txt") )) -ge 1 ] || { say "no kernel mail seen"; fail=1; }
look() { c php bin/console ezpublish:legacy:script bin/php/x_mail.php --siteaccess=legacy_admin 2>/dev/null | grep '^INI ' | tr '\n' ';'; }
from() { python3 - "$here/rcpt.txt.mail" <<'P'
import re,sys
f=re.findall(rb"(?m)^From: .*?<?([^\s<>]+@[^\s<>]+?)>?\s*$",open(sys.argv[1],"rb").read()); print("sender of the last kernel mail:",f[-1].decode() if f and re.search(rb"example\.(com|org)$",f[-1]) else "not an example address" if f else "none")
P
}
sed -i 's/echo "INI $n: ",$i->variable("MailSettings",$n)==""?"empty":"set"/$w=$i->variable("MailSettings",$n);echo "INI $n: ",$w==""?"empty":(preg_match("~@example\\.(com|org)$~",$w)?$w:"another address")/' $x/bin/php/x_mail.php
say "as shipped: $(look) $(from)"
sed -i "/^parameters:/a\\    ngsite.default.mail.sender_email: 'site@example.com'" app/config/parameters.yml; step "cache:clear" c php bin/console cache:clear
say "sender set in app/config/parameters.yml: $(look)"
if ! look | grep -q 'site@example.com'; then sed -i "s/^    ngsite.default.mail.sender_email: .*/    ngsite.default.mail.sender_email: 'site@example.com'/" src/AppBundle/Resources/config/parameters.yml; step "cache:clear" c php bin/console cache:clear; say "sender set in src/AppBundle/Resources/config/parameters.yml: $(look)"; fi
say "check for the note: $(c php bin/console debug:container --parameter=ngsite.default.mail.sender_email 2>&1 | grep -oE '[A-Za-z0-9.]+@example.com' | tr '\n' ' '), line $(grep -n 'ngsite.default.mail.sender_email' src/AppBundle/Resources/config/parameters.yml | cut -d: -f1) of src/AppBundle/Resources/config/parameters.yml"
look | grep -q 'EmailSender: site@example.com' || { say "sender not in effect FAILED"; fail=1; }
t python3 "$here/.github/kern.py"; sleep 2; say "$(from)"
sed -i 's|MailSettings/Transport: .*|MailSettings/Transport: "file"|' src/AppBundle/Resources/config/legacy.yml; step "cache:clear" c php bin/console cache:clear; say "Transport file in src/AppBundle/Resources/config/legacy.yml: $(look)"
a0=$(( $(count) + $(wc -l < "$here/rcpt.txt") )); t python3 "$here/.github/kern.py"; sleep 2; n=$(( $(count) + $(wc -l < "$here/rcpt.txt") - a0 )); say "with it: mails that left $n, mail files: $(find -L $x/var var -name '*.mail' 2>/dev/null | sed -E 's#/[^/]+$##' | sort | uniq -c | tr '\n' ' ')"; [ $n = 0 ] || fail=1
# what happens to mails of the Symfony side while delivery is off
find var -name '*.message*' | sed -E 's#/[^/]+$##' | sort | uniq -c > ../sp.txt; say "stored before: $(tr '\n' ' ' < ../sp.txt)"
c php bin/console swiftmailer:email:send --from=me@example.com --to=old@example.com --subject=Old --body=Old > ../y.txt 2>&1; say "console answer: $(grep -vE '^\s*$' ../y.txt | tail -1 | cut -c1-120)"
say "stored after: $(find var -name '*.message*' | sed -E 's#/[^/]+$##' | sort | uniq -c | tr '\n' ' ')"; c php bin/console swiftmailer:spool:send > ../y.txt 2>&1; say "spool:send with delivery off: $(grep -vE '^\s*$' ../y.txt | tail -1 | cut -c1-120), stored: $(find var -name '*.message*' | wc -l), left: $(grep -c old@example.com "$here/rcpt.txt")"
[ $fail = 0 ] && say "ALL OK" || say "NOT OK"; exit $fail
