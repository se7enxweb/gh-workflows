#!/usr/bin/env bash
# One form of the 1.3 demo, sent as shipped and then with a mailer set.
set -u; here=$PWD; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 "$@"; }
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then echo "@@@ 1.3.0.22|$n: ok"; else echo "@@@ 1.3.0.22|$n: FAILED"; tail -40 "$here/step.txt" | cut -c1-500; return 1; fi; }
step "create-project" c composer create-project se7enxweb/exponential-platform-nexus:1.3.0.22 nexus || exit 1
cd nexus; echo 'DATABASE_URL="sqlite:///%kernel.project_dir%/var/data.db"' >> .env.local
step "exponential:install" c php bin/console exponential:install exponential-media --no-interaction || exit 1
step "yarn install" c yarn install --non-interactive; step "theme" c yarn build:dev || step "theme, prod" c yarn build:prod
grep -nE '^MAILER_DSN|^SERVER_ENV|^APP_ENV' .env
sudo python3 "$here/.github/sink.py" "$here/rcpt.txt" & sleep 2
for m in shipped set; do
    [ $m = set ] && sed -i -E "s/^(    ngsite.default.site_settings.google_tag_manager_code:).*/\1 ''/" config/app/server/dev/app.yaml && echo '@@@ 1.3.0.22|tag setting emptied'
    [ $m = set ] && echo 'MAILER_DSN=smtp://127.0.0.1:25' >> .env.local
    if [ $m = set ]; then
        find src/LegacySettings src/ezpublish_legacy ezpublish_legacy/settings ezpublish_legacy/extension -follow -name bcwebsitestatistics.ini.append.php > "$here/ini.txt" 2>/dev/null
        while read -r f; do grep -qE '^Urchin=G-' "$f" && echo "@@@ 1.3.0.22|preset ID in $f"; done < "$here/ini.txt"
        echo "@@@ 1.3.0.22|settings files with the ID emptied: $(while read -r f; do sed -i --follow-symlinks 's/^Urchin=.*/Urchin=/' "$f"; echo x; done < "$here/ini.txt" | wc -l)"
        step "caches of the Exponential kernel" c php bin/console ezpublish:legacy:script bin/php/ezcache.php --clear-all --allow-root-user
    fi
    step "cache:clear" c php bin/console cache:clear; sudo truncate -s0 "$here/rcpt.txt"
    c php -S 127.0.0.1:8080 -t public public/index.php > "$here/server.log" 2>&1 & p=$!; sleep 3
    python3 "$here/.github/form.py" send var/data.db | sed "s/^/@@@ 1.3.0.22|mailer $m|/"; sleep 3
    python3 "$here/.github/form.py" who - "$here/rcpt.txt" config/app/server/dev/app.yaml | sed "s/^/@@@ 1.3.0.22|mailer $m|/"
    echo "@@@ 1.3.0.22|mailer $m|front page $(curl -s -o "$here/f.html" -w '%{http_code}' http://127.0.0.1:8080/), lines with the tag's address: $(grep -c googletagmanager "$here/f.html")"
    code=$(curl -s -L -o "$here/l.html" -w '%{http_code}' http://127.0.0.1:8080/legacy_site/); echo "@@@ 1.3.0.22|$m|page of the Exponential kernel $code, $(wc -c < "$here/l.html") bytes, scripts of the statistics: $(grep -cE 'gtag/js|bcwebsitestatistics_gtag' "$here/l.html"), with an ID: $(grep -cE 'data-bc-ga-id="G-' "$here/l.html")"
    kill $p; grep -iE 'transport|messenger|CRITICAL' var/log/dev.log 2>/dev/null | tail -5 | cut -c1-300; sleep 1
done
