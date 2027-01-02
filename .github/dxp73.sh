#!/usr/bin/env bash
# Platform 3.3 on its lowest PHP: which package still asks for a newer one? Resolution only, security check on.
set -u; php=$1; r=$PWD
t() { local n=$1 d=$r/w/$RANDOM; mkdir -p "$d"; cd "$d"; curl -sf https://raw.githubusercontent.com/se7enxweb/exponential-platform-dxp/3.3/composer.json > composer.json
    X=$2 php -r '$d=json_decode(file_get_contents("composer.json")); $q=$d->require; $q->{"se7enxweb/synergy"}="~5.4.62"; $q->{"se7enxweb/twig"}="~3.11.9 || ~3.19.6"; foreach(array_filter(explode(";",getenv("X"))) as $l){[$k,$v]=explode("=",$l,2);$q->$k=$v;} file_put_contents("composer.json",json_encode($d,JSON_PRETTY_PRINT|JSON_UNESCAPED_SLASHES));'
    if composer update --dry-run --no-scripts --no-plugins --no-progress --ignore-platform-req='ext-*' > out.txt 2>&1; then echo "@@@ $n|$php|YES|$(grep -oE 'Locking (se7enxweb/(twig|jwt|synergy|friendsofsymfony-http-cache)|friendsofsymfony/http-cache|lcobucci/[a-z]+|lexik/[a-z-]+) \([^)]*\)' out.txt | cut -c9- | sort -u | tr '\n' ' ')"; else echo "@@@ $n|$php|NO"; cut -c1-500 out.txt | head -45; fi; grep -i advisor out.txt | head -3; cd "$r"; }
t "jwt line" 'se7enxweb/jwt=~3.4.8 || ~4.3.3'
t "jwt line and our cache library" 'se7enxweb/jwt=~3.4.8 || ~4.3.3;se7enxweb/friendsofsymfony-http-cache=~2.17.1.1'
exit 0
