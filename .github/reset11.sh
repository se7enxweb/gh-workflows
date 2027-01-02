#!/usr/bin/env bash
# Nexus 1.1: a new password by mail, tried to the end with the corrected sign-in listener, in both administrations.
set -u; here=$PWD; v=$1; fail=0; say() { echo "@@@ $v|$*"; }; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 "$@"; }
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then say "$n: ok"; else say "$n: FAILED"; tail -30 "$here/step.txt" | cut -c1-400; fail=1; return 1; fi; }
t() { local rc; "$@" > "$here/t.txt" 2>&1; rc=$?; while read -r l; do say "$AN ${l#LOOK }"; done < "$here/t.txt"; [ $rc = 0 ] || fail=1; }
step "create-project" c composer create-project "se7enxweb/exponential-platform-nexus:$v" nexus || exit 1
cd nexus; printf 'APP_ENV=prod\nSERVER_ENVIRONMENT=dev\nAPP_SECRET=%s\nDATABASE_URL="sqlite:///%%kernel.project_dir%%/var/data_%%kernel.environment%%.db"\nMESSENGER_TRANSPORT_DSN=sync://\nMAILER_URL=smtp://127.0.0.1:25\nMAILER_DSN=smtp://127.0.0.1:25\n' "$(openssl rand -hex 32)" > .env.local
step "exponential:install" c php bin/console exponential:install exponential-media --no-interaction || exit 1
step "yarn install" c yarn install --non-interactive; step "theme" c yarn build:prod; step "translations" c php bin/console bazinga:js-translation:dump public/assets --merge-domains; step "yarn ez" c yarn ez
sed -i "s/^swiftmailer:/swiftmailer:\n    sender_address: 'sender@example.com'/" config/packages/swiftmailer.yaml; say "sender set: $(grep -c "^    sender_address: 'sender@example.com'" config/packages/swiftmailer.yaml)"
sudo python3 "$here/.github/sink2.py" "$here/rcpt.txt" > "$here/sink.txt" 2>&1 &
db=$(ls var/data_prod.db) || exit 1; sqlite3 "$db" "update ezuser set email='you@example.com' where login='admin'"; cp "$db" "$here/start.db"
f=vendor/se7enxweb/admin-ui-bundle/bundle/EventListener/SecurityListener.php; cp "$f" "$here/published.php"
run() { c php bin/console cache:clear > "$here/step.txt" 2>&1 || say "cache:clear FAILED"; c php -S 127.0.0.1:8000 -t public public/index.php > "$here/server.log" 2>&1 & p=$!; sleep 3; }
for a in adminui ngadminui; do
    AN="$a, published:"; \cp -f "$here/published.php" "$f"; run; echo "@@@ $v|$AN forgot-password answers $(curl -s -o /dev/null -w '%{http_code} to %{redirect_url}' "http://127.0.0.1:8000/$a/user/forgot-password")"; kill $p; sleep 1
    AN="$a, corrected:"; \cp -f "$here/.github/SL-3.x.php" "$f"; \cp -f "$here/start.db" "$db"; sudo truncate -s0 "$here/rcpt.txt" "$here/rcpt.txt.mail" 2>/dev/null; run
    export ADMIN="http://127.0.0.1:8000/$a"
    t python3 "$here/.github/reset2.py" ask "$here/rcpt.txt.mail"; sleep 3; say "$AN mails: $(wc -l < "$here/rcpt.txt")"; t python3 "$here/.github/reset2.py" use "$here/rcpt.txt.mail"
    for u in /content/dashboard /user/settings/list /user/forgot-password-x /a/b/user/forgot-password; do say "$AN still closed $u $(curl -s -o /dev/null -w '%{http_code} to %{redirect_url}' "http://127.0.0.1:8000/$a$u")"; done
    kill $p; sleep 1
done
[ $fail = 0 ] && say "ALL OK" || { say "NOT OK"; tail -40 var/log/prod.log 2>/dev/null | grep -E 'CRITICAL|ERROR' | cut -c1-400 | tail -8; }; exit $fail
