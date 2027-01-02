#!/usr/bin/env bash
# A new project in debug mode: all templates are compiled and loaded, as created and after composer update.
set -u; here=$PWD; t=$1 v=$2; say() { echo "@@@ $t $v|$*"; }; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 "$@"; }
c composer create-project --no-interaction "se7enxweb/exponential-platform-$t:$v" p > cp.txt 2>&1 < /dev/null; say "create-project ends with $?"; tail -4 cp.txt | cut -c1-250
cd p || exit 1
printf 'APP_ENV=dev\nAPP_DEBUG=1\nAPP_SECRET=%s\nDATABASE_URL="sqlite:///%%kernel.project_dir%%/var/data_dev.db"\nMESSENGER_TRANSPORT_DSN=sync://\n' "$(openssl rand -hex 32)" > .env.local
look() { say "$1: $(c composer show 2>/dev/null | grep -E '^(se7enxweb/(twig|synergy|site-bundle)|twig/twig|symfony/twig-bundle) ' | awk '{print $1" "$2}' | tr '\n' ',')"
  c composer why se7enxweb/twig 2>/dev/null | cut -c1-120 | head -4
  c php bin/console cache:clear --no-warmup > /dev/null 2>&1 < /dev/null; c php -d display_errors=1 bin/console cache:warmup > ../w.txt 2>&1 < /dev/null; say "$1: templates in debug mode end with $?; compiled files $(find var/cache/dev* -path '*twig*' -name '*.php' 2>/dev/null | wc -l), on the debug class $(grep -rlE 'extends .*DebugTemplate' var/cache/dev*/twig 2>/dev/null | wc -l)"; grep -E 'Fatal|must be compatible|CRITICAL|Error' ../w.txt | sort -u | cut -c1-330 | head -4; }
look "as created"
c composer update --no-interaction --no-progress > ../up.txt 2>&1 < /dev/null; say "composer update ends with $?"; grep -E 'Upgrading|Installing|Removing|Locking' ../up.txt | grep -E 'twig|synergy|site-bundle' | sort -u | cut -c1-160; grep -E 'Fatal|must be compatible|returned with|could not be resolved' ../up.txt | sort -u | cut -c1-330 | head -5
look "after composer update"
d=$(ls -d vendor/se7enxweb/site-bundle 2>/dev/null); if [ -n "$d" ] && [ -f "$d/bundle/Templating/Twig/LegacyDebugTemplate.php" ]; then
  for f in Environment LegacyDebugTemplate; do curl -fsSL -o "$d/bundle/Templating/Twig/$f.php" "https://raw.githubusercontent.com/se7enxweb/site-bundle/13767424f1be60819608234c1745869b7a54b3b1/bundle/Templating/Twig/$f.php"; done; look "with the corrected bundle"; fi
exit 0
