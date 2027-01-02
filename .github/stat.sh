#!/usr/bin/env bash
# One form of the 1.3 demo, sent as shipped and then with a mailer set.
set -u; here=$PWD; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 "$@"; }
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then echo "@@@ 1.3.0.22|$n: ok"; else echo "@@@ 1.3.0.22|$n: FAILED"; tail -40 "$here/step.txt" | cut -c1-500; return 1; fi; }
step "create-project" c composer create-project se7enxweb/exponential-platform-nexus:1.3.0.22 nexus || exit 1
cd nexus; echo 'DATABASE_URL="sqlite:///%kernel.project_dir%/var/data.db"' >> .env.local
step "exponential:install" c php bin/console exponential:install exponential-media --no-interaction || exit 1
step "yarn install" c yarn install --non-interactive; step "theme" c yarn build:dev || step "theme, prod" c yarn build:prod
grep -nE '^MAILER_DSN|^SERVER_ENV|^APP_ENV' .env
L=ezpublish_legacy; X=$L/extension/bcwebsitestatistics; ls -ld $L/settings/override src/LegacySettings/override 2>&1 | cut -c1-200
grep -rn "ActiveExtensions\[\]=bcwebsitestatistics\|ActiveAccessExtensions\[\]=bcwebsitestatistics" -R $L/settings src/LegacySettings src/ezpublish_legacy/app/settings | cut -c1-160
look() { # <label>
    for o in --clear-tag=ini --clear-id=template-block --clear-id=content; do c php bin/console ezpublish:legacy:script bin/php/ezcache.php "$o" --allow-root-user > "$here/cc.txt" 2>&1 || { echo "@@@ $v|$1|$o ends with an error"; tail -5 "$here/cc.txt"; }; done
    c php -S 127.0.0.1:8080 -t public public/index.php > "$here/server.log" 2>&1 & p=$!; sleep 3
    for u in /legacy_site/ /legacy_site/user/login /legacy_site/content/view/sitemap/2; do
        code=$(curl -s -L -o "$here/l.html" -w '%{http_code}' "http://127.0.0.1:8080$u")
        echo "@@@ $v|$1|$u $code, $(wc -c < "$here/l.html") bytes, Google lines: $(grep -cE 'googletagmanager|google-analytics|gtag\(' "$here/l.html"), closing html: $(grep -c '</html>' "$here/l.html"), template error on the page: $(grep -ciE 'unknown operator|operator .*not registered|fatal error' "$here/l.html")"
    done
    grep -rhiE "bc_ga_urchin" $L/var/log $L/var/*/log var/log 2>/dev/null | sort | uniq -c | sort -rn | head -3 | cut -c1-260; find $L/var/log $L/var/*/log -name '*.log' -exec truncate -s0 {} + 2>/dev/null; kill $p; sleep 1
}
v=$(grep -oE '"Version" => "[^"]*|.Version. => .[^,]*' $X/ezinfo.php | head -1 | tr -dc '0-9.'); look "as shipped"
for w in v1.0.5 v1.0.6 v1.0.17 v1.0.19 v1.0.20; do
    curl -sSL "https://codeload.github.com/se7enxweb/bcwebsitestatistics/tar.gz/refs/tags/$w" | tar xz -C "$here"; d="$here/bcwebsitestatistics-${w#v}"; [ -d "$d" ] || { echo "@@@ $w|no files"; exit 1; }
    \cp -rf "$d/." $X/; c php bin/console ezpublish:legacy:script bin/php/ezpgenerateautoloads.php -e > /dev/null 2>&1; v=$w; look "as on the sites"
    f=$L/settings/override/bcwebsitestatistics.ini.append.php; [ -e $f ] && echo "@@@ $w|an override file exists already"
    printf '<?php /* #?ini charset="utf-8"?\n\n[BCWebsiteStatisticsSettings]\nUrchin=disabled\n\n*/ ?>\n' > $f; look "one override file, Urchin=disabled"; mv $f "$here/kept-$w.php"; look "override file taken away again"
done
mapfile -t A < <(grep -rlE "^Active(Access)?Extensions\[\]=bcwebsitestatistics" -R $L/settings src/LegacySettings src/ezpublish_legacy/app/settings | xargs -n1 realpath | sort -u); echo "@@@ $v|switched on in ${#A[@]} files"
for f in "${A[@]}"; do sed -i -E '/^Active(Access)?Extensions\[\]=bcwebsitestatistics/d' "$f"; done; c php bin/console ezpublish:legacy:script bin/php/ezpgenerateautoloads.php -e > /dev/null 2>&1; look "extension switched off"
