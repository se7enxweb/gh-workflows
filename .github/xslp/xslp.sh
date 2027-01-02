#!/usr/bin/env bash
# A page with an XML text, opened over HTTP: as published, with the newest package, and with the corrected one.
set -u; here=$PWD; v=$1 env=$2 t=$here/.github/xslp; case $v in v1.1*) l=2.x want='^2.0.5' ;; *) l=1.9.x want='^1.9.5' ;; esac
say() { echo "@@@ $v $env|$*"; }; SE=; DBE=; [ $l = 1.9.x ] && { DBE=pdo_sqlite; SE=$env; }
c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 DISABLE_V8_COMPILE_CACHE=1 NODE_OPTIONS=--openssl-legacy-provider ${SE:+SYMFONY_ENV=$SE} ${DBE:+DATABASE_DRIVER=$DBE} "$@"; }
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then say "$n: ok"; else say "$n: FAILED"; tail -40 "$here/step.txt" | cut -c1-500; return 1; fi; }
step "create-project" c composer create-project "se7enxweb/exponential-platform-nexus:$v" nexus || exit 1
cd nexus
if [ $l = 1.9.x ]; then
    web=web front=web/app.php
    sed -i -e 's/env(DATABASE_DRIVER): .*/env(DATABASE_DRIVER): pdo_sqlite/' -e 's/env(DATABASE_CHARSET): .*/env(DATABASE_CHARSET): utf8/' -e 's/env(DATABASE_VERSION): .*/env(DATABASE_VERSION): "3.37"/' -e "s/env(SYMFONY_SECRET): .*/env(SYMFONY_SECRET): $(openssl rand -hex 32)/" app/config/parameters.yml
    step "cache:clear" c php bin/console cache:clear || exit 1
    step "ezplatform:install" c php bin/console ezplatform:install "$3" || exit 1
else
    web=public front=public/index.php
    printf 'APP_ENV=%s\nAPP_SECRET=%s\nDATABASE_URL="sqlite:///%%kernel.project_dir%%/var/data_%%kernel.environment%%.db"\nMESSENGER_TRANSPORT_DSN=sync://\nMAILER_DSN=null://null\n' "$env" "$(openssl rand -hex 32)" > .env.local
    step "exponential:install" c php bin/console exponential:install "$3" --no-interaction || exit 1
fi
step "yarn install" c yarn install --non-interactive; step "site theme" c yarn "build:$env"
db=$(ls var/data_"$env".db) || exit 1; python3 "$t/put.py" "$db" > "$here/urls.txt" 2> "$here/put.txt" || { say "put FAILED"; cat "$here/put.txt"; exit 1; }; say "$(head -1 "$here/put.txt")"
if [ $l = 1.9.x ] && [ "$env" = prod ]; then
    printf 'services:\n    trial.html5: { alias: ezpublish.fieldType.ezxmltext.converter.html5, public: true }\n' > app/config/trial.yml
    sed -i '0,/^imports:/s//imports:\n    - { resource: trial.yml }/' app/config/config.yml
fi
see() {
    local n=$1 p k u code; step "$n, cache:clear" c php bin/console cache:clear
    cat var/log*/"$env".log 2>/dev/null | wc -l > "$here/before"
    c php -S 127.0.0.1:8080 -t $web $front > "$here/server.log" 2>&1 & p=$!; sleep 4
    say "$n: $(composer show se7enxweb/ezplatform-xmltext-fieldtype 2>/dev/null | grep ^versions)"
    while read -r k u; do
        code=$(curl -s -L -m 240 -o "$here/p.html" -w '%{http_code}' "http://127.0.0.1:8080$u")
        say "$n, $k text: $code, heading $(grep -c Trialheading "$here/p.html"), text $(grep -cE 'Trialtext|Trialbroken' "$here/p.html"), list $(grep -c Triallist "$here/p.html"), cell $(grep -c Trialcell "$here/p.html"), title $(grep -oiE '<title>[^<]{0,170}' "$here/p.html" | head -1 | cut -c8-)"
    done < "$here/urls.txt"
    kill $p; sleep 1
    cat var/log*/"$env".log 2>/dev/null | tail -n +"$(( $(cat "$here/before") + 1 ))" | grep -E 'CRITICAL|ERROR' | sed -E 's/^\[[^]]*\] //' | cut -c1-330 | sort | uniq -c | sort -rn | head -5 | while read -r x; do say "$n, log: $x"; done
    if [ -f app/config/trial.yml ]; then c php "$t/cmp.php" "$t/samples" "$here/$(echo "$n" | tr -dc a-z).json" > "$here/cmp.txt" 2>&1 && say "$n: samples stored" || { say "$n: samples FAILED"; tail -5 "$here/cmp.txt" | cut -c1-400; }; fi
}
see "as published"
step "composer require $want" composer require --no-scripts --no-interaction "se7enxweb/ezplatform-xmltext-fieldtype:$want" || exit 1
see "newest package"
\cp -r "$t/new-$l/." vendor/se7enxweb/ezplatform-xmltext-fieldtype/
see "corrected package"
if [ -f "$here/aspublished.json" ] && [ -f "$here/correctedpackage.json" ]; then python3 "$t/cmp.py" "$here/aspublished.json" "$here/correctedpackage.json" | while IFS= read -r x; do say "compared: $x"; done; fi
exit 0
