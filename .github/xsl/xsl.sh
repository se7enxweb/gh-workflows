#!/usr/bin/env bash
# XML text as published and with the newest package of the line
set -u; here=$PWD; v=$1 want=$2; say() { echo "@@@ $v|$*"; }
composer create-project --no-scripts --no-interaction --no-progress "se7enxweb/exponential-platform-nexus:$v" nexus > o.txt 2>&1 || { say "create-project FAILED"; tail -30 o.txt; exit 1; }
cd nexus; r() { composer show se7enxweb/ezplatform-xmltext-fieldtype 2>/dev/null | grep -E '^versions' | while read -r x; do say "$1: $x"; done; php -d error_reporting=8191 "$here/.github/xsl/xsl.php" 2>&1 | head -20 | while read -r x; do say "$1: $x"; done; }
r published
composer require --no-scripts --no-interaction --no-progress "se7enxweb/ezplatform-xmltext-fieldtype:$want" > ../o.txt 2>&1 || { say "require $want FAILED"; tail -40 ../o.txt; exit 1; }
grep -E '^  - (Upgrading|Downgrading|Installing|Removing)' ../o.txt | while read -r x; do say "moved $x"; done
r "$want"
