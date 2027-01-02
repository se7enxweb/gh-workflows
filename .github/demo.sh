#!/usr/bin/env bash
# A new project with the corrected demo data: installation, front page, demo forms, recipients.
set -u; here=$PWD; v=$1 ref=$2 own=${3:-}; fail=0; say() { echo "@@@ $v|$*"; }; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 "$@"; }
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then say "$n: ok"; else say "$n: FAILED"; tail -30 "$here/step.txt" | cut -c1-400; fail=1; return 1; fi; }
ns=; [ -n "$own" ] || ns=--no-scripts
step "create-project" c composer create-project $ns "se7enxweb/exponential-platform-nexus:$v" nexus || exit 1
cd nexus
DB="sqlite:///%kernel.project_dir%/var/data_prod.db"; printf 'APP_ENV=prod\nSERVER_ENVIRONMENT=dev\nAPP_SECRET=%s\nDATABASE_URL="%s"\nMESSENGER_TRANSPORT_DSN=sync://\n' "$(openssl rand -hex 32)" "$DB" > .env.local
for d in vendor/*/media-site-data; do say "data package: $d $(c composer show "${d#vendor/}" 2>/dev/null | grep -E '^versions' | tr -s ' ')"; curl -fsSL -o "$d/netgen-media/data.sql" "https://raw.githubusercontent.com/se7enxweb/media-site-data/$ref/netgen-media/data.sql" || { say "data FAILED"; exit 1; }; done
[ -n "$own" ] && for d in sqlite mysql postgresql; do curl -fsSL -o data/$d/media_data.sql "https://raw.githubusercontent.com/se7enxweb/exponential-platform-nexus/$own/data/$d/media_data.sql" || { say "own data FAILED"; exit 1; }; done
if [ -n "$ns" ]; then core=52cda3dcb5d308cc20d34bced52bfebc9c28af5c; [[ $v = v6* ]] && core=2fb677014589bffe46f3fe3cca079cdbbff908c0; for d in sqlite mysql postgresql; do curl -fsSL -o vendor/se7enxweb/exponential-platform-dxp-core/data/$d/media_data.sql "https://raw.githubusercontent.com/se7enxweb/core/$core/data/$d/media_data.sql" || { say "core data FAILED"; exit 1; }; done; say "core data from $core"; fi
if [[ $v = v6* ]]; then b=vendor/se7enxweb/site-installer-bundle/bundle/Resources/config/services.yaml; mv vendor/netgen/media-site-data vendor/se7enxweb/media-site-data && curl -fsSL -o $b https://raw.githubusercontent.com/se7enxweb/site-installer-bundle/31f0a7642a01466a38ff2e283bde696ef596882a/bundle/Resources/config/services.yaml && say "installer path: $(grep -oE 'vendor/[a-z0-9]+/media-site-data[a-z/-]*' $b)" || { say "installer FAILED"; exit 1; }; fi
say "code that names the data: $(grep -rlE 'media-site-data|media_data\.sql' src config vendor/se7enxweb vendor/netgen --include='*.php' --include='*.yaml' --include='*.yml' 2>/dev/null | head -8 | tr '\n' ' ')"
[ -n "$ns" ] && { step "legacy links" c php bin/install-legacy-links; step "legacy assets" c php bin/console ezpublish:legacy:assets_install --symlink --relative --force public; }
step "exponential:install exponential-media" c php bin/console exponential:install exponential-media --no-interaction || exit 1
[ -n "$ns" ] && { step "assets:install" c php bin/console assets:install --symlink --relative public; step "legacy extensions" c php bin/console ezpublish:legacybundles:install_extensions --relative; step "ngsite:symlink:project" c php bin/console ngsite:symlink:project; step "legacy autoloads" c php bin/console ezpublish:legacy:script bin/php/ezpgenerateautoloads.php; }
step "yarn install" c yarn install --non-interactive; step "site theme" c yarn build:prod; step "cache:clear" c php bin/console cache:clear
c php -S 127.0.0.1:8080 -t public public/index.php > ../server.log 2>&1 &
sleep 4; python3 "$here/.github/demo.py" var/data_prod.db > ../t.txt 2>&1 || fail=1; while read -r l; do say "$l"; done < ../t.txt
if [ -n "$ns" ]; then # the second demo of these lines comes from media-site-data and needs MariaDB
    docker run -d --name db -p 3307:3306 -e MARIADB_ROOT_PASSWORD=root -e MARIADB_DATABASE=nexus mariadb:10.11 --character-set-server=utf8mb4 --collation-server=utf8mb4_unicode_520_ci > /dev/null; for i in $(seq 1 60); do docker exec db mariadb -uroot -proot nexus -e 'select 1' > /dev/null 2>&1 && break; sleep 2; done; sleep 3
    sed -i 's|^DATABASE_URL=.*|DATABASE_URL="mysql://root:root@127.0.0.1:3307/nexus?serverVersion=10.11.0-MariaDB\&charset=utf8mb4"|' .env.local; c php bin/console cache:clear > /dev/null 2>&1
    step "exponential:install netgen-media" c php bin/console exponential:install netgen-media --no-interaction && { step "cache:clear" c php bin/console cache:clear; c php bin/console cache:pool:clear --all > /dev/null 2>&1; python3 "$here/.github/demo.py" mysql > ../t.txt 2>&1 || fail=1; while read -r l; do say "netgen-media: $l"; done < ../t.txt; }
fi
[ $fail = 0 ] && say "ALL OK" || { say "NOT OK"; tail -30 var/log/prod.log 2>/dev/null | grep -E 'CRITICAL|ERROR' | cut -c1-400 | tail -6; }; exit $fail
