#!/usr/bin/env bash
# varnish.sh VERSION INSTALLTYPE: a published project behind a real Varnish; what reaches Varnish before and after the change of FOSHttpCache
set -u; V=$1 TYPE=$2; H=$(cd "$(dirname "$0")"; pwd); O=$RUNNER_TEMP/o; mkdir -p "$O"; W=http://www.example.com; U=
say(){ echo "@@@ $V|$*"; }; clean(){ sed 's/\x1b\[[0-9;]*m//g' "$1" | grep -vE '^ *$'; }
must(){ echo "== $*"; "$@" > "$O/x" 2>&1 < /dev/null || { say "setup failed: $*"; clean "$O/x" | tail -50 | cut -c1-500; exit 1; }; }
C="php bin/console"; say "PHP $(php -r 'echo PHP_VERSION;'), COMPOSER_NO_AUDIT=${COMPOSER_NO_AUDIT:-unset}"
# ---- Varnish 6.0 with the rules the bundle ships; only the port of the web server is another one
must composer create-project "se7enxweb/exponential-platform-nexus:$V" project --no-progress --no-scripts; cd project
mkdir "$O/vcl"; cp vendor/se7enxweb/ezplatform-http-cache/docs/varnish/vcl/*.vcl "$O/vcl/"; sed -i 's/\.port = "80"/.port = "8080"/' "$O/vcl/parameters.vcl"
IMG=; for base in debian:11 debian:10; do  # Varnish with the xkey module; the first one that takes the rules as they are
  { echo "FROM $base"; [ "$base" = debian:10 ] && echo "RUN sed -i -e 's/deb.debian.org/archive.debian.org/;s/security.debian.org/archive.debian.org/' -e '/-updates/d' /etc/apt/sources.list"; echo "RUN apt-get update && apt-get install -y --no-install-recommends varnish varnish-modules"; } > "$O/Dockerfile"
  docker build -q -t "v-${base/:/-}" - < "$O/Dockerfile" > "$O/x" 2>&1 || { echo "$base: no image"; tail -5 "$O/x"; continue; }
  docker run --rm -v "$O/vcl:/etc/varnish:ro" "v-${base/:/-}" varnishd -C -f /etc/varnish/varnish5.vcl > /dev/null 2> "$O/x" && { IMG="v-${base/:/-}"; break; }; say "$base does not take the rules: $(grep -vE '^ *$' "$O/x" | head -4 | tr '\n' ' ' | cut -c1-250)"
done; [ -n "$IMG" ] || exit 1
docker run -d --name varnish --network host -v "$O/vcl:/etc/varnish:ro" "$IMG" varnishd -F -a 127.0.0.1:6081 -T none -f /etc/varnish/varnish5.vcl -s malloc,256m -p http_resp_hdr_len=32k -p http_resp_size=128k -p http_req_hdr_len=32k -p http_req_size=128k > /dev/null || { say "no Varnish"; exit 1; }
sleep 5; docker ps --format '{{.Names}} {{.Status}}' | grep -q '^varnish Up' || { say "Varnish does not run"; docker logs varnish 2>&1 | tail -30; exit 1; }
say "$(docker exec varnish varnishd -V 2>&1 | head -1)"
docker exec varnish varnishlog -g request -q 'ReqMethod ne "GET" and ReqMethod ne "POST"' -i Begin,ReqMethod,ReqURL,ReqHeader,RespStatus,RespReason > "$O/purges" 2>/dev/null &
# ---- the project, steps of the guide
export SYMFONY_ENV=prod SYMFONY_DEBUG=0 SYMFONY_SECRET=$(openssl rand -hex 32) DATABASE_DRIVER=pdo_sqlite DATABASE_CHARSET=utf8 DATABASE_VERSION=3.37
cp app/config/parameters.yml.dist app/config/parameters.yml
sudo apt-get install -y nginx-light > /dev/null 2>&1; FPM=$(command -v php-fpm8.3) || { sudo apt-get install -y php8.3-fpm > /dev/null 2>&1; FPM=$(command -v php-fpm8.3); }; sudo systemctl stop nginx php8.3-fpm 2>/dev/null; command -v nginx; echo "$FPM"
which convert || sudo apt-get install -y imagemagick > /dev/null 2>&1
must $C cache:clear; must $C assets:install web --symlink --relative; must $C ezpublish:legacy:assets_install --symlink --relative; must $C ezpublish:legacybundles:install_extensions --relative
must $C ngsite:symlink:project; must $C ngsite:symlink:legacy; must $C ezpublish:legacy:script bin/php/ezpgenerateautoloads.php
[ -e ezpublish_legacy/extension/app ] || ln -s ../../src/AppBundle/ezpublish_legacy/extension/app ezpublish_legacy/extension/app
if [ ! -L ezpublish_legacy/var/site/storage ]; then [ -d ezpublish_legacy/var/site/storage ] && mv ezpublish_legacy/var/site/storage ezpublish_legacy/var/site/storage-empty; mkdir -p ezpublish_legacy/var/site; ln -s ../../../src/AppBundle/ezpublish_legacy/var/site/storage ezpublish_legacy/var/site/storage; fi
[ -e web/bundles/app ] || ln -s ../../src/AppBundle/Resources/public web/bundles/app
must $C ezplatform:install "$TYPE"; must $C bazinga:js-translation:dump web/assets --merge-domains; must yarn install --non-interactive --network-timeout 600000; must yarn build:prod
export SYMFONY_HTTP_CACHE=0 SYMFONY_TRUSTED_PROXIES=127.0.0.1 HTTPCACHE_PURGE_TYPE=varnish HTTPCACHE_PURGE_SERVER=http://127.0.0.1:6081 PHP_CLI_SERVER_WORKERS=4
conf(){ R=$O/srv; mkdir -p "$R"
  printf '[global]\nerror_log=%s/fpm.log\ndaemonize=no\n[www]\nlisten=%s/fpm.sock\npm=static\npm.max_children=4\nclear_env=no\ncatch_workers_output=yes\nphp_admin_value[memory_limit]=1G\nphp_admin_value[max_execution_time]=240\n' "$R" "$R" > "$R/fpm.conf"
  cat > "$R/nginx.conf" <<N
daemon off; pid $R/nginx.pid; error_log $R/nginx.log; events {}
http { include /etc/nginx/mime.types; access_log $R/access.log; client_body_temp_path $R/b; proxy_temp_path $R/p; fastcgi_temp_path $R/f; uwsgi_temp_path $R/u; scgi_temp_path $R/s; large_client_header_buffers 8 64k;
server { listen 127.0.0.1:8080; root $PWD/web; location / { try_files \$uri /app.php\$is_args\$args; }
location = /app.php { include /etc/nginx/fastcgi_params; fastcgi_param SCRIPT_FILENAME \$document_root/app.php; fastcgi_pass unix:$R/fpm.sock; fastcgi_read_timeout 240; fastcgi_buffer_size 128k; fastcgi_buffers 16 128k; } } }
N
}
server(){ conf; [ -n "${SP:-}" ] && { kill $SP $NP; wait $SP $NP 2>/dev/null; }; must $C cache:clear; $C cache:pool:clear cache.global_clearer > /dev/null 2>&1
  "$FPM" -y "$R/fpm.conf" > "$R/fpm.out" 2>&1 & SP=$!; nginx -c "$R/nginx.conf" > "$R/nginx.out" 2>&1 & NP=$!; sleep 3; kill -0 $SP && kill -0 $NP || { say "server FAILED"; tail -5 "$R"/*.out "$R"/*.log; exit 1; }
  say "the web server itself: $(curl -s -L -m 240 -o "$O/d" -w '%{http_code}' -H 'Host: www.example.com' http://127.0.0.1:8080/)"; }
get(){ curl -s -L -m 200 --connect-to www.example.com:80:127.0.0.1:6081 -D "$O/h" -o "$O/p" -w '%{http_code}' "$W$1"; }
h(){ grep -i "^$1:" "$O/h" | tail -1 | tr -d '\r' | cut -d' ' -f2-; }
fill(){ get "$U" > "$O/c"; sleep 3; get "$U" > "$O/c"; [ "$(cat "$O/c")" = 200 ] && [ "$(h X-Cache)" = HIT ]; }
pick(){ php "$H/helper.php" pick > "$O/list" 2> "$O/e"; say "$(wc -l < "$O/list") texts to choose from"; grep -v Deprecated "$O/e" | tail -8 | cut -c1-400; [ -s "$O/list" ] || return 1; k=0
  while IFS=$'\t' read -r id loc u f t lang text; do U=$u; get "$U" > "$O/c"; [ "$(cat "$O/c")" = 200 ] || { echo "$(cat "$O/c") $u" >> "$O/codes"; continue; }; grep -qF "$text" "$O/p" || continue; k=$((k+1)); [ $k -gt 15 ] && break; fill || { echo "   $u ($t, $f): $(cat "$O/c") $(h X-Cache) $(h Cache-Control)"; continue; }; ID=$id F=$f LANG_=$lang; say "page $u (class $t, field $f): 200, comes from Varnish"; return 0; done < "$O/list"
  say "no page comes from Varnish"; cut -c1-3 "$O/codes" | sort | uniq -c; head -3 "$O/codes"; get / ; head -30 "$O/h"; grep -E "CRITICAL|ERROR" var/logs/prod.log | cut -c1-500 | sort | uniq -c | sort -rn | head; tail -5 "$O"/srv/*.log; return 1; }
sent(){ sleep 2; grep -cE 'ReqMethod +PURGE' "$O/purges"; }
new(){ # was the page fetched from the web server again after the time $1? A soft purge gives the first visitor the old page.
  get "$U" > /dev/null; sleep 4; get "$U" > /dev/null; a=$(h Age); [ "$(( $(date +%s) - ${a:-0} ))" -ge "$1" ] && echo NEW || echo old; }
command_(){ # name, command...
  n=$1; shift; fill || say "$n: the page was not in Varnish before"; sleep 3; p=$(sent); t=$(date +%s); c=0; "$@" > "$O/x" 2>&1 < /dev/null || c=$?
  m=$(clean "$O/x" | grep -vE 'Deprecated|^ *!' | head -4 | cut -c1-160 | tr '\n' ' '); say "$STATE|$n: exit $c, $(( $(sent) - p )) PURGE reached Varnish, page $(new $t)|$m"; }
rounds(){ STATE=$1; php "$H/helper.php" client 2>&1 | grep -v Deprecated | while read -r l; do say "$STATE|$l"; done
  command_ "tag command" $C fos:httpcache:invalidate:tag ez-all; command_ "path command" $C fos:httpcache:invalidate:path "$W$U"
  N=$2; fill || say "the page was not in Varnish before"; sleep 3; p=$(sent); t=$(date +%s); python3 -I "$H/rest.py" "$ID" "$F" "$LANG_" "HCMARK$N changed text"; r=$?
  q=$(( $(sent) - p )); w=$(new $t); g=old; grep -q "HCMARK$N" "$O/p" && g=NEW; curl -s -m 200 -H 'Host: www.example.com' -H 'X-Forwarded-Port: 80' -o "$O/d" "http://127.0.0.1:8080$U"; d=old; grep -q "HCMARK$N" "$O/d" && d=NEW
  say "$STATE|publishing (exit $r): $q PURGE reached Varnish, page $w, text for visitors: $g, text from the web server itself: $d"
  echo "-- log of the project"; grep -hE 'Invalid handle|ProxyUnreachable|ExceptionCollection|CRITICAL' var/logs/prod.log | tail -5 | cut -c1-400; }
server; pick || exit 1
file=vendor/se7enxweb/friendsofsymfony-http-cache/src/ProxyClient/AbstractProxyClient.php; say "published file $(sha1sum < $file | cut -c1-12)"
echo "-- in the compiled container"; grep -rhoE "new \\\\[A-Za-z\\\\]*VarnishProxyClientFactory\([^;]*;|->buildProxyClient\([^;]*;" var/cache/prod/Container*/ | sort | uniq -c | cut -c1-400
rounds before 1
cp "$H/AbstractProxyClient.php" $file; say "changed file $(sha1sum < $file | cut -c1-12)"; server; pick || exit 1; rounds after 2
# ---- a Varnish that does not run must not stop the editor
docker stop -t 2 varnish > /dev/null; t=$(date +%s); $C fos:httpcache:invalidate:tag ez-all > "$O/x" 2>&1; say "after|Varnish stopped, tag command: exit $?, $(( $(date +%s) - t )) s|$(clean "$O/x" | grep -v Deprecated | head -3 | cut -c1-200 | tr '\n' ' ')"
echo "-- requests Varnish got that are no GET and no POST"; grep -E 'ReqMethod|ReqURL|ReqHeader|RespStatus|RespReason' "$O/purges" | sort | uniq -c | sort -rn | head -60 | cut -c1-300
say "headers without a value: $(grep -cE 'ReqHeader +[A-Za-z-]+: *$' "$O/purges")"; say finished
