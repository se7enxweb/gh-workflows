#!/usr/bin/env bash
# A page with an XML text, opened over HTTP: as published, with the newest package, and with the corrected one.
set -u; here=$PWD; v=$1 env=$2 t=$here/.github/xslp; case $v in v1.1*) l=2.x want='^2.0.5' ;; *) l=1.9.x want='^1.9.5' ;; esac
say() { echo "@@@ $v $env|$*"; }; SE=; DBE=; [ $l = 1.9.x ] && { DBE=pdo_sqlite; SE=$env; }
c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 DISABLE_V8_COMPILE_CACHE=1 NODE_OPTIONS=--openssl-legacy-provider ${SE:+SYMFONY_ENV=$SE} ${DBE:+DATABASE_DRIVER=$DBE} "$@"; }
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then say "$n: ok"; else say "$n: FAILED"; tail -40 "$here/step.txt" | cut -c1-500; return 1; fi; }
if [ $l = 1.9.x ] && [ "$env" = dev ]; then # the documented way to finish a project that stopped at the Redis client
    step "create-project, stops at the Redis client" c composer create-project "se7enxweb/exponential-platform-nexus:$v" nexus
    cd nexus || exit 1; sed -i 's/^\( *profiler_storage_driver:\).*/\1 phpredis/' app/config/default_parameters.yml; sed -i 's/^\( *\)alias: symfony_profiler$/&\n\1logging: false/' app/config/dev/config.yml
    grep -A8 "^snc_redis" app/config/dev/config.yml; step "composer install" c composer install || exit 1
else step "create-project" c composer create-project "se7enxweb/exponential-platform-nexus:$v" nexus || exit 1; cd nexus; fi
if [ $l = 1.9.x ]; then
    web=web front=web/app.php
    sed -i -e 's/env(DATABASE_DRIVER): .*/env(DATABASE_DRIVER): pdo_sqlite/' -e 's/env(DATABASE_CHARSET): .*/env(DATABASE_CHARSET): utf8/' -e 's/env(DATABASE_VERSION): .*/env(DATABASE_VERSION): "3.37"/' -e "s/env(SYMFONY_SECRET): .*/env(SYMFONY_SECRET): $(openssl rand -hex 32)/" app/config/parameters.yml
    step "cache:clear" c php bin/console cache:clear || exit 1
    step "ezplatform:install" c php bin/console ezplatform:install "$3" || exit 1
else
    web=public front=public/index.php
    printf 'APP_ENV=%s\nAPP_SECRET=%s\nDATABASE_URL="sqlite:///%%kernel.project_dir%%/var/data_%%kernel.environment%%.db"\nMESSENGER_TRANSPORT_DSN=sync://\nMAILER_DSN=null://null\nAPP_HTTP_CACHE=1\nHTTPCACHE_PURGE_SERVER=http://127.0.0.1:8080\n' "$env" "$(openssl rand -hex 32)" > .env.local
    step "exponential:install" c php bin/console exponential:install "$3" --no-interaction || exit 1
fi
step "yarn install" c yarn install --non-interactive; step "site theme" c yarn "build:$env"
db=$(ls var/data_"$env".db) || exit 1; 
if [ $l = 1.9.x ] && [ "$env" = prod ]; then
    printf 'services:\n    trial.html5: { alias: ezpublish.fieldType.ezxmltext.converter.html5, public: true }\n' > app/config/trial.yml
    sed -i '0,/^imports:/s//imports:\n    - { resource: trial.yml }/' app/config/config.yml
fi
P=ezplatform-xmltext-fieldtype; log() { cat var/log*/"$env".log 2>/dev/null; }
serve() { # nginx with PHP-FPM, as on a server; the test server of PHP does not know the requests that empty an HTTP cache
    local r=$here/srv; mkdir -p $r
    printf '[global]\nerror_log=%s/fpm.log\ndaemonize=no\n[www]\nlisten=%s/fpm.sock\npm=static\npm.max_children=4\nclear_env=yes\ncatch_workers_output=yes\nphp_admin_value[memory_limit]=1G\nphp_admin_value[max_execution_time]=240\n%s\n' $r $r "${SE:+env[SYMFONY_ENV]=$SE
env[DATABASE_DRIVER]=$DBE}" > $r/fpm.conf
    cat > $r/nginx.conf <<N
daemon off; pid $r/nginx.pid; error_log $r/nginx.log; events {}
http { include /etc/nginx/mime.types; access_log $r/access.log; client_body_temp_path $r/b; proxy_temp_path $r/p; fastcgi_temp_path $r/f; uwsgi_temp_path $r/u; scgi_temp_path $r/s;
server { listen 127.0.0.1:8080; root $PWD/$web; location / { try_files \$uri /${front#*/}\$is_args\$args; }
location = /${front#*/} { include /etc/nginx/fastcgi_params; fastcgi_param SCRIPT_FILENAME \$document_root/${front#*/}; fastcgi_pass unix:$r/fpm.sock; fastcgi_read_timeout 240; fastcgi_buffer_size 128k; fastcgi_buffers 16 128k; } } }
N
    \rm -f "$r/fpm.sock"
    case $FPM in *cgi*) PHP_FCGI_CHILDREN=3 PHP_FCGI_MAX_REQUESTS=100000 "$FPM" -b "$r/fpm.sock" > $r/fpm.out 2>&1 & fp=$! ;; *) "$FPM" -y $r/fpm.conf > $r/fpm.out 2>&1 & fp=$! ;; esac
    nginx -c $r/nginx.conf > $r/nginx.out 2>&1 & np=$!; sleep 3
    kill -0 $fp && kill -0 $np || { say "server FAILED"; tail -5 $r/*.out $r/*.log; exit 1; }
}
stop() { kill $fp $np; wait $fp $np 2>/dev/null; }
FPM=$(command -v php-fpm8.3 || command -v php-fpm || command -v php-cgi8.3 || command -v php-cgi) || { say "no PHP-FPM"; exit 1; }; say "server: nginx with ${FPM##*/}"
open_pages() { # state
    local n=$1 p k u code; log | wc -l > "$here/before"
    serve
    while read -r k u; do
        code=$(curl -s -L -m 240 -D "$here/h.txt" -o "$here/p.html" -w '%{http_code}' "http://127.0.0.1:8080$u")
        say "$n, $k text: $code, heading $(grep -c Trialheading "$here/p.html"), text $(grep -cE 'Trialtext|Trialbroken' "$here/p.html"), bold $(grep -c '<strong>bold</strong>' "$here/p.html"), list $(grep -c Triallist "$here/p.html"), cell $(grep -c Trialcell "$here/p.html"), layout $(grep -c 'ngl-block' "$here/p.html"), cache $(grep -iE '^(x-symfony-cache|age):' "$here/h.txt" | tr -d '\r' | tr '\n' ' '), title $(grep -oiE '<title>[^<]{0,150}' "$here/p.html" | head -1 | cut -c8-)"
        [ $l = 1.9.x ] && [ "$env" = dev ] && [ "$code" = 500 ] && python3 "$t/trace.py" "$here/p.html" | while IFS= read -r x; do say "$n, $k: $x"; done
        case $n in own*|*old*) say "$n, $k: $(tr '\n' ' ' < "$here/p.html" | grep -oE '.{60}Trialheading.{200}' | head -1)" ;; esac
    done < "$here/urls.txt"
    stop; grep -hE "Fatal|memory|exited|Warning|upstream" "$here"/srv/{fpm.log,fpm.out,nginx.log} 2>/dev/null | sort | uniq -c | sort -rn | head -4 | cut -c1-400 | while read -r x; do say "$n, server: $x"; done; \rm -f "$here"/srv/{fpm,nginx}.log
    log | tail -n +"$(( $(cat "$here/before") + 1 ))" | grep -E 'CRITICAL|ERROR|WARNING' | sed -E 's/^\[[^]]*\] //; s#/home/runner/work/gh-workflows/gh-workflows/##g' | cut -c1-460 | sort | uniq -c | sort -rn | head -6 | while read -r x; do say "$n, log: $x"; done
}
ring() { serve; c php bin/console fos:httpcache:invalidate:tag ez-all; local r=$?; stop; tail -3 "$here/srv/access.log"; return $r; }
clear() { step "$1: cache:clear" c php bin/console cache:clear; }
clear "untouched demo"; CH=
if [ $l = 1.9.x ]; then
    python3 "$t/put.py" "$db" visitor-addresses > "$here/cand.txt" 2> "$here/put.txt" || cat "$here/put.txt"; say "addresses to try: $(wc -l < "$here/cand.txt"), $(head -2 "$here/cand.txt" | tr '\n' ' ')"
    serve; : > "$here/chosen.txt"; n=0
    while read -r o x u; do
        [ "$(wc -l < "$here/chosen.txt")" = 2 ] && break; grep -q "^$o " "$here/chosen.txt" && continue; n=$((n+1)); [ $n -gt 60 ] && break
        code=$(curl -s -L -m 240 -o "$here/p.html" -w '%{http_code}' "http://127.0.0.1:8080$u"); echo "$code $u" >> "$here/tried.txt"; [ "$code" = 200 ] && echo "$o $x $u" >> "$here/chosen.txt"
    done < "$here/cand.txt"; stop
    say "tried: $(cut -d' ' -f1 "$here/tried.txt" | sort | uniq -c | tr -s ' \n' ' '), chosen: $(tr '\n' ';' < "$here/chosen.txt")"; [ "$(wc -l < "$here/chosen.txt")" = 2 ] || { say "no two pages"; exit 1; }
    awk '{print (NR==1?"first":"second"), $3}' "$here/chosen.txt" > "$here/urls.txt"; CH=$here/chosen.txt
else python3 "$t/put.py" "$db" only-the-addresses > "$here/urls.txt" 2> /dev/null; fi
open_pages "untouched demo"
python3 "$t/put.py" "$db" $CH > "$here/urls.txt" 2> "$here/put.txt" || { say "put FAILED"; cat "$here/put.txt"; exit 1; }; while read -r x; do say "$x"; done < "$here/put.txt"
samples() { [ -f app/config/trial.yml ] || return 0; c php "$t/cmp.php" "$t/samples" "$here/$1.json" > "$here/cmp.txt" 2>&1 && say "$1: samples stored" || { say "$1: samples FAILED"; tail -5 "$here/cmp.txt" | cut -c1-400; }; }
clear "as published"; say "as published: $(composer show se7enxweb/$P | grep ^versions)"; samples before
say "layout rules on: $(python3 "$t/rules.py" "$db" 0)"; clear "no layout"; open_pages "as published, no layout"
say "layout rules on: $(python3 "$t/rules.py" "$db" 1)"; clear "with layout"; open_pages "as published, with layout"
hc=var/cache/$env/http_cache; [ -d $hc ] && { \cp -r $hc "$here/old_http_cache"; say "HTTP cache kept: $(find $hc -type f | wc -l) files"; }
# the corrected package, offered by a local repository until it is published
new=$([ $l = 2.x ] && echo 2.0.6 || echo 1.9.6)
if [ -z "${PUBLISHED:-}" ]; then
mkdir "$here/fixed"; curl -fsSL "https://codeload.github.com/se7enxweb/$P/tar.gz/refs/heads/$l" | tar xz -C "$here/fixed" --strip-components=1 || exit 1
\cp -r "$t/full-$l/." "$here/fixed/"; sed -i 's#"name": "ezsystems/#"name": "se7enxweb/#' "$here/fixed/composer.json"
fi
\cp composer.lock "$here/old.lock"
[ -z "${PUBLISHED:-}" ] && c composer config repositories.fixed "{\"type\":\"path\",\"url\":\"../fixed\",\"options\":{\"symlink\":false,\"versions\":{\"se7enxweb/$P\":\"$new\"}}}"
if [ $l = 2.x ]; then step "composer update se7enxweb/$P" c composer update se7enxweb/$P --no-interaction || exit 1
else step "composer require se7enxweb/$P:^$new" c composer require "se7enxweb/$P:^$new" --no-interaction || exit 1; fi
python3 - "$here/old.lock" composer.lock <<'E' | while read -r x; do say "moved: $x"; done
import json,sys
a,b=[{p['name']:p['version'] for k in('packages','packages-dev') for p in json.load(open(f))[k]} for f in sys.argv[1:]]
for n in sorted(set(a)|set(b)):
    if a.get(n)!=b.get(n): print(n,a.get(n),'->',b.get(n))
E
say "after the update, before cache:clear:"; open_pages "updated, caches not cleared"
clear "updated"
if [ -z "${PUBLISHED:-}" ] && [ $l = 2.x ] && [ -d "$here/old_http_cache" ]; then # as with a cache that cache:clear does not reach
    mkdir -p $hc; \cp -r "$here/old_http_cache/." $hc/; open_pages "updated, old HTTP cache"
    step "fos:httpcache:invalidate:tag ez-all" ring; cat "$here/step.txt" | grep . | head -3
fi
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
