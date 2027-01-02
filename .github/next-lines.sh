#!/usr/bin/env bash
# Resolves the next composer.json of each template with Composer's security check on. Nothing is installed.
set -u; php=$1; fail=0; root=$PWD
t() { # repository, branch, twig requirement or -, 1 with the twig conflict
    local d=$root/w/$RANDOM; mkdir -p "$d"; cd "$d"; curl -sf "https://raw.githubusercontent.com/se7enxweb/$1/$2/composer.json" > composer.json || { echo "@@@ $1 $2|$php|not read"; fail=1; cd "$root"; return; }
    T=$3 C=$4 php -r '$d=json_decode(file_get_contents("composer.json")); $d->require->{"se7enxweb/synergy"}="~5.4.62"; $d->require->{"se7enxweb/jwt"}="~4.3.3"; if(getenv("T")!=="-")$d->require->{"se7enxweb/twig"}=getenv("T"); if(!isset($d->conflict))$d->conflict=new stdClass; $d->conflict->{"lcobucci/jwt"}="<4.3.3 || >=5.0 <5.6.3 || >=5.7 <5.7.1"; if(getenv("C"))foreach(["twig/twig","twig/intl-extra"] as $n)$d->conflict->{$n}="<3.19.4 || >=3.20 <3.32.1"; file_put_contents("composer.json",json_encode($d,JSON_PRETTY_PRINT|JSON_UNESCAPED_SLASHES));'
    composer update --dry-run --no-scripts --no-plugins --no-progress --ignore-platform-req='ext-*' > out.txt 2>&1; rc=$?
    echo "@@@ $1 $2|$php|$([ $rc = 0 ] && echo YES || echo NO)|$(grep -oE 'Locking (se7enxweb/(twig|jwt|synergy)|twig/(twig|intl-extra)|lcobucci/jwt) \([^)]*\)' out.txt | cut -c9- | sort -u | tr '\n' ' ')"
    grep -iE 'advisor' out.txt | head -4 | cut -c1-300; [ $rc = 0 ] || { fail=1; cut -c1-700 out.txt | head -50; }; cd "$root"
}
v=${php/./}
if [ "$v" -ge 80 ]; then t exponential-platform-legacy 3.x '~3.19.6' 1; t exponential-platform-nexus 1.1.0.x '~3.19.6' 1; fi
if [ "$v" -ge 82 ]; then t exponential-platform-nexus 1.2.0.x - ''; fi
if [ "$v" -ge 74 ]; then t exponential-platform-dxp-skeleton 4.6 '~3.11.9 || ~3.19.6' ''; t exponential-platform-v4x-dxp-skeleton 4.6 '~3.11.9 || ~3.19.6' ''; fi
t exponential-platform-dxp 3.3 '~3.11.9 || ~3.19.6' ''
exit $fail
