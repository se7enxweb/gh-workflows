#!/usr/bin/env bash
# Mails of the Exponential kernel in a new project: do they leave with the shipped settings, and which lines stop them or send them through an SMTP server?
set -u; here=$PWD; v=$1; fail=0; say() { echo "@@@ $v|$*"; }; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 "$@"; }
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then say "$n: ok"; else say "$n: FAILED"; tail -30 "$here/step.txt" | cut -c1-400; fail=1; return 1; fi; }
case $v in v1.1*) set=config/app/packages/legacy.yaml; sa="ngadminui legacy_admin"; prof=exponential-media;; *) set=config/packages/ez_publish_legacy.yaml; sa="legacy_site legacy_admin"; prof=exponential-media;; esac
ns=--no-scripts; [[ $v = v1.1* ]] && ns=
step "create-project" c composer create-project $ns "se7enxweb/exponential-platform-nexus:$v" nexus || exit 1
cd nexus; say "shipped: $(grep -hE '^MAILER_(DSN|URL)=' .env | tr '\n' ' ')"
printf 'APP_ENV=prod\nSERVER_ENVIRONMENT=dev\nAPP_SECRET=%s\nDATABASE_URL="sqlite:///%%kernel.project_dir%%/var/data_prod.db"\nMESSENGER_TRANSPORT_DSN=sync://\n' "$(openssl rand -hex 32)" > .env.local
if [ -n "$ns" ]; then step "legacy links" c php bin/install-legacy-links; step "legacy assets" c php bin/console ezpublish:legacy:assets_install --symlink --relative --force public; fi
step "exponential:install" c php bin/console exponential:install "$prof" --no-interaction || exit 1
[ -n "$ns" ] && { step "assets:install" c php bin/console assets:install --symlink --relative public; step "legacy extensions" c php bin/console ezpublish:legacybundles:install_extensions --relative; step "ngsite:symlink:project" c php bin/console ngsite:symlink:project; step "legacy autoloads" c php bin/console ezpublish:legacy:script bin/php/ezpgenerateautoloads.php; }
step "cache:clear" c php bin/console cache:clear
db=var/data_prod.db; for t in ezuser ibexa_user; do sqlite3 "$db" "update $t set email='you@example.com' where login='admin'" 2>/dev/null && say "test address set in $t"; done
printf '#!/bin/sh\n{ cat; echo; echo =====END; } >> %s/sm.txt\n' "$here" > "$here/sm.sh"; chmod +x "$here/sm.sh"; : > "$here/sm.txt"
sudo python3 "$here/.github/sink2.py" "$here/rcpt.txt" > "$here/sink.txt" 2>&1 &
sleep 2; x=ezpublish_legacy
cat > $x/bin/php/x_mail.php <<'P'
<?php
$i = eZINI::instance();
foreach ( array( 'Transport', 'TransportServer', 'TransportPort' ) as $n ) echo "INI $n=", $i->hasVariable( 'MailSettings', $n ) ? $i->variable( 'MailSettings', $n ) : '(none)', "\n";
foreach ( array( 'AdminEmail', 'EmailSender' ) as $n ) { $w = $i->variable( 'MailSettings', $n ); echo "INI $n: ", $w == '' ? 'empty' : ( preg_match( '~@example\.(com|org)$~', $w ) ? $w : 'another address' ), "\n"; }
$m = new eZMail(); $m->setSender( $i->variable( 'MailSettings', 'EmailSender' ) ?: 'nobody@example.com' ); $m->setReceiver( 'you@example.com' ); $m->setSubject( 'Test' ); $m->setBody( 'Test' );
echo "INI send: ", eZMailTransport::send( $m ) ? 'true' : 'false', "\n";
P
a=$(echo $sa | cut -d' ' -f1)
n() { echo "sendmail $(grep -c '^=====END' "$here/sm.txt"), SMTP $(wc -l < "$here/rcpt.txt" 2>/dev/null || echo 0)"; }
script() { c php -d sendmail_path="$here/sm.sh" bin/console ezpublish:legacy:script bin/php/x_mail.php --siteaccess=$a > "$here/x.txt" 2>&1; grep -q '^INI send' "$here/x.txt" || { tail -8 "$here/x.txt" | cut -c1-300; say "script FAILED"; fail=1; }; say "$1: $(grep '^INI ' "$here/x.txt" | sed 's/^INI //' | tr '\n' ';')"; }
web() { c php -d sendmail_path="$here/sm.sh" -S 127.0.0.1:8080 -t public public/index.php > "$here/server.log" 2>&1 & p=$!; sleep 4; for s in $sa; do python3 "$here/.github/kern5.py" "http://127.0.0.1:8080/$s" > "$here/t.txt" 2>&1; while read -r l; do say "$1, /$s: $l"; done < "$here/t.txt"; done; kill $p; sleep 1; }
say "files with an active Transport line: $(grep -rlE '^Transport=' $x/settings/override/ $x/settings/siteaccess/ src 2>/dev/null | sort -u | tr '\n' ' ')"
say "mails so far: $(n)"; script "as shipped"; say "mails after the script: $(n)"; web "as shipped"; say "mails after the pages: $(n)"
[ "$(grep -c '^=====END' "$here/sm.txt")" -ge 1 ] && say "RESULT kernel mail left although the mailer is null" || say "RESULT no kernel mail left"
cp $set "$here/set.yaml"
change() { cp "$here/set.yaml" $set; python3 "$here/.github/kern5set.py" $set "$@" || { say "change FAILED"; fail=1; }; c php bin/console cache:clear > "$here/step.txt" 2>&1 || { say "cache:clear FAILED"; tail -5 "$here/step.txt" | cut -c1-300; fail=1; }; say "lines in $set: $(diff "$here/set.yaml" $set | grep '^>' | tr -s ' ' | tr '\n' ';')"; }
b=$(n); change Transport=file AdminEmail=admin@example.com EmailSender=site@example.com; script "with file"; web "with file"; say "mails with file: before $b, after $(n); mail files: $(find -L $x/var var -name '*.mail' 2>/dev/null | sed -E 's#/[^/]+$##' | sort | uniq -c | tr -s ' ' | tr '\n' ' ')"; [ "$b" = "$(n)" ] && say "RESULT file: nothing left" || { say "RESULT file: mail left FAILED"; fail=1; }
b=$(n); change Transport=smtp TransportServer=127.0.0.1 TransportPort=25 TransportUser= TransportPassword= AdminEmail=admin@example.com EmailSender=site@example.com; script "with smtp"; web "with smtp"; say "mails with smtp: before $b, after $(n)"
[ "$(wc -l < "$here/rcpt.txt")" -ge 1 ] && say "RESULT smtp: sent through the SMTP server" || { say "RESULT smtp FAILED"; fail=1; }
[ $fail = 0 ] && say "ALL OK" || say "NOT OK"; exit $fail
