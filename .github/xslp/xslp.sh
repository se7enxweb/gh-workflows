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
    printf 'APP_ENV=%s\nAPP_SECRET=%s\nDATABASE_URL="sqlite:///%%kernel.project_dir%%/var/data_%%kernel.environment%%.db"\nMESSENGER_TRANSPORT_DSN=sync://\nMAILER_DSN=null://null\nAPP_HTTP_CACHE=1\n' "$env" "$(openssl rand -hex 32)" > .env.local
    step "exponential:install" c php bin/console exponential:install "$3" --no-interaction || exit 1
fi
step "yarn install" c yarn install --non-interactive; step "site theme" c yarn "build:$env"
db=$(ls var/data_"$env".db) || exit 1; python3 "$t/put.py" "$db" > "$here/urls.txt" 2> "$here/put.txt" || { say "put FAILED"; cat "$here/put.txt"; exit 1; }; say "$(head -1 "$here/put.txt")"
if [ $l = 1.9.x ] && [ "$env" = prod ]; then
    printf 'services:\n    trial.html5: { alias: ezpublish.fieldType.ezxmltext.converter.html5, public: true }\n' > app/config/trial.yml
    sed -i '0,/^imports:/s//imports:\n    - { resource: trial.yml }/' app/config/config.yml
fi
P=ezplatform-xmltext-fieldtype; log() { cat var/log*/"$env".log 2>/dev/null; }
open_pages() { # state
    local n=$1 p k u code; log | wc -l > "$here/before"
    c php -S 127.0.0.1:8080 -t $web $front > "$here/server.log" 2>&1 & p=$!; sleep 4
    while read -r k u; do
        code=$(curl -s -L -m 240 -o "$here/p.html" -w '%{http_code}' "http://127.0.0.1:8080$u")
        say "$n, $k text: $code, heading $(grep -c Trialheading "$here/p.html"), text $(grep -cE 'Trialtext|Trialbroken' "$here/p.html"), bold $(grep -c '<strong>bold</strong>' "$here/p.html"), list $(grep -c Triallist "$here/p.html"), cell $(grep -c Trialcell "$here/p.html"), layout $(grep -c 'ngl-block' "$here/p.html"), title $(grep -oiE '<title>[^<]{0,150}' "$here/p.html" | head -1 | cut -c8-)"
    done < "$here/urls.txt"
    kill $p; sleep 1
    log | tail -n +"$(( $(cat "$here/before") + 1 ))" | grep -E 'CRITICAL|ERROR' | sed -E 's/^\[[^]]*\] //; s#/home/runner/work/gh-workflows/gh-workflows/##g' | cut -c1-460 | sort | uniq -c | sort -rn | head -4 | while read -r x; do say "$n, log: $x"; done
}
clear() { step "$1: cache:clear" c php bin/console cache:clear; }
samples() { [ -f app/config/trial.yml ] || return 0; c php "$t/cmp.php" "$t/samples" "$here/$1.json" > "$here/cmp.txt" 2>&1 && say "$1: samples stored" || { say "$1: samples FAILED"; tail -5 "$here/cmp.txt" | cut -c1-400; }; }
clear "as published"; say "as published: $(composer show se7enxweb/$P | grep ^versions)"; samples before
say "layout rules on: $(python3 "$t/rules.py" "$db" 0)"; clear "no layout"; open_pages "as published, no layout"
say "layout rules on: $(python3 "$t/rules.py" "$db" 1)"; clear "with layout"; open_pages "as published, with layout"
# the corrected package, offered by a local repository until it is published
new=$([ $l = 2.x ] && echo 2.0.6 || echo 1.9.6); mkdir "$here/fixed"; curl -fsSL "https://codeload.github.com/se7enxweb/$P/tar.gz/refs/heads/$l" | tar xz -C "$here/fixed" --strip-components=1 || exit 1
\cp -r "$t/full-$l/." "$here/fixed/"; sed -i 's#"name": "ezsystems/#"name": "se7enxweb/#' "$here/fixed/composer.json"
\cp composer.lock "$here/old.lock"
c composer config repositories.fixed "{\"type\":\"path\",\"url\":\"../fixed\",\"options\":{\"symlink\":false,\"versions\":{\"se7enxweb/$P\":\"$new\"}}}"
if [ $l = 2.x ]; then step "composer update se7enxweb/$P" c composer update se7enxweb/$P --no-interaction || exit 1
else step "composer require se7enxweb/$P:^$new" c composer require "se7enxweb/$P:^$new" --no-interaction || exit 1; fi
python3 - "$here/old.lock" composer.lock <<'E' | while read -r x; do say "moved: $x"; done
import json,sys
a,b=[{p['name']:p['version'] for k in('packages','packages-dev') for p in json.load(open(f))[k]} for f in sys.argv[1:]]
for n in sorted(set(a)|set(b)):
    if a.get(n)!=b.get(n): print(n,a.get(n),'->',b.get(n))
E
say "after the update, before cache:clear:"; open_pages "updated, caches not cleared"
clear "updated"; [ $l = 2.x ] && step "fos:httpcache:invalidate:tag ez-all" c php bin/console fos:httpcache:invalidate:tag ez-all
open_pages "updated, with layout"; samples after
python3 "$t/rules.py" "$db" 0 > /dev/null; clear "no layout"; open_pages "updated, no layout"; python3 "$t/rules.py" "$db" 1 > /dev/null
# a project with its own stylesheets: one is missing, one fails for a text
mkdir -p trial; cat > trial/fails.xsl <<'X'
<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:php="http://php.net/xsl" exclude-result-prefixes="php"><xsl:template match="strong"><xsl:value-of select="php:function('intdiv', 1, 0)"/></xsl:template></xsl:stylesheet>
X
conf=config/app/packages/trial2.yaml; [ $l = 1.9.x ] && { conf=app/config/trial2.yml; echo 'parameters: {}' > $conf; sed -i '0,/^imports:/s//imports:\n    - { resource: trial2.yml }/' app/config/config.yml; }
for f in missing fails; do
    printf 'ezpublish:\n    system:\n        default:\n            fieldtypes:\n                ezxml:\n                    custom_tags:\n                        - { path: "%s/trial/%s.xsl", priority: 20 }\n' "$PWD" $f > $conf
    clear "own stylesheet $f"; open_pages "own stylesheet $f"
done
if [ -f "$here/before.json" ] && [ -f "$here/after.json" ]; then python3 "$t/cmp.py" "$here/before.json" "$here/after.json" | while IFS= read -r x; do say "compared: $x"; done; fi
exit 0
