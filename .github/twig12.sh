#!/usr/bin/env bash
# A new Nexus 1.2 project in debug mode after composer update: which classes are used, and do pages open.
set -u; say() { echo "@@@ 1.2|$*"; }; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 "$@"; }; here=$PWD
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then say "$n: ok"; else say "$n: FAILED"; tail -25 "$here/step.txt" | cut -c1-400; return 1; fi; }
step "create-project" c composer create-project "se7enxweb/exponential-platform-nexus:v1.2.0.18" nexus || exit 1
cd nexus; printf 'APP_ENV=dev\nAPP_DEBUG=1\nSERVER_ENVIRONMENT=dev\nAPP_SECRET=%s\nDATABASE_URL="sqlite:///%%kernel.project_dir%%/var/data_dev.db"\nMESSENGER_TRANSPORT_DSN=sync://\n' "$(openssl rand -hex 32)" > .env.local
step "cache:clear" c php bin/console cache:clear; step "install" c php bin/console exponential:install exponential-media --no-interaction || exit 1
step "yarn install" c yarn install --non-interactive; step "site theme" c yarn build:dev
cat > ../ver.php <<'P'
<?php require $argv[1].'/vendor/autoload.php'; use Composer\InstalledVersions as I;
echo 'twig/twig version ',json_encode(I::getVersion('twig/twig')),' '; foreach(I::getAllRawData() as $d) echo '[',$d['root']['name'],': ',json_encode($d['versions']['twig/twig']??null),'] '; echo 'Twig ',Twig\Environment::VERSION,' ',(new ReflectionClass('Twig\Environment'))->getFileName(),"\n";
P
# writes down, in the running project, what Composer's data say where the debug class is chosen
probe() { f=vendor/se7enxweb/site-bundle/bundle/Templating/Twig/Environment.php; php -r '$f=$argv[1]; $t=file_get_contents($f); $a="        \$className = DebugTemplate::class;\n"; if (substr_count($t,$a)!==1) exit(3); if (!str_contains($t,"probe.txt")) file_put_contents($f,str_replace($a,$a."        static \$told = false; if (!\$told) { \$told = true; \$o = PHP_SAPI.\": twig/twig \".json_encode(InstalledVersions::getVersion(\"twig/twig\")); foreach (InstalledVersions::getAllRawData() as \$d) { \$o .= \" | \".\$d[\"root\"][\"install_path\"].\" \".json_encode(\$d[\"versions\"][\"twig/twig\"][\"version\"] ?? null).\" \".json_encode(\$d[\"versions\"][\"se7enxweb/twig\"][\"version\"] ?? null); } file_put_contents(\"".$argv[2]."/probe.txt\", \$o.\"\\n\", FILE_APPEND); }\n",$t));' "$f" "$here"; say "probe placed: $?, $(php -l $f)"; : > "$here/probe.txt"; }
told() { sort "$here/probe.txt" | uniq -c | cut -c1-900 | head -6 | while read -r l; do say "$1: composer data: $l"; done; }
look() { say "$1: $(c composer show 2>/dev/null | grep -E '^(se7enxweb/(twig|synergy|site-bundle)|twig/twig) ' | awk '{print $1" "$2}' | tr '\n' ',')"; say "$1: $(php ../ver.php "$PWD" 2>&1 | tail -1 | cut -c1-500)"
  c php bin/console cache:clear --no-warmup > ../cc.txt 2>&1 < /dev/null; say "$1: cache:clear --no-warmup ends with $?, compiled files left: $(find var/cache/dev/twig -name '*.php' 2>/dev/null | wc -l)"
  c php -d display_errors=1 bin/console cache:warmup > ../w.txt 2>&1 < /dev/null; say "$1: cache:warmup ends with $?"; grep -hE 'Fatal|must be compatible|CRITICAL' ../w.txt ../cc.txt | sort -u | cut -c1-330 | head -4
  cls; c php -d display_errors=1 -S 127.0.0.1:8080 -t public public/index.php > ../server.log 2>&1 & p=$!; sleep 3
  for u in / /adminui/login /admin/login /login /Fit-Healthy; do code=$(curl -sS -L -m 240 -o ../pg.html -w '%{http_code} %{url_effective}' "http://127.0.0.1:8080$u"); say "$1: page $u: $code, $(wc -c < ../pg.html) bytes, START marks $(grep -c 'START .*html.twig' ../pg.html), $(grep -ohE 'Fatal error.{0,260}|must be compatible.{0,200}|<title>[^<]*' ../pg.html | head -2 | tr '\n' ' ')"; done
  cls; kill $(pgrep -P $p) $p 2>/dev/null; sleep 1; grep -hE 'Fatal|must be compatible' ../server.log | sort -u | cut -c1-330 | head -3; }
cls() { say "   compiled: $(grep -rhoE 'extends (\\?[A-Za-z\\]*Template)\b' var/cache/dev/twig 2>/dev/null | sort | uniq -c | tr -s ' ' | tr '\n' ',')"; }
probe; look "as created"; told "as created"; step "composer update" c composer update --no-interaction --no-progress; probe; look "after composer update"; told "after composer update"; exit 0
