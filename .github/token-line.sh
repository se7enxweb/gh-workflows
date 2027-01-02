#!/usr/bin/env bash
# Asks Composer, with its security check on: does the bundle install in a project of one's own, and do the templates take the new jwt line?
set -u
php=$1 root=$PWD; mkdir -p w
show() { grep -E 'Locking (se7enxweb/(twig|jwt|exponential-platform-custom-tags-bundle|ezplatform-richtext|fieldtype-richtext)|twig/twig|lcobucci/jwt|lexik/jwt)' out.txt; }
own() { # name, requirements
    local d=$root/w/$RANDOM n=$1; shift; mkdir "$d"; cd "$d"; composer init -q --name=local/project --stability=stable
    if composer require --dry-run --no-progress --no-plugins --no-scripts --ignore-platform-req='ext-*' "$@" > out.txt 2>&1; then echo "@@@ $n|$php|YES"; show; else echo "@@@ $n|$php|NO"; cut -c1-900 out.txt | head -60; fi; cd "$root"
}
tpl() { # package, version, conflict line, our version
    local d=$root/w/$RANDOM; export L=$3 O=$4; composer create-project -q --no-install --no-scripts --no-plugins "se7enxweb/$1" "$d" "$2" || { echo "@@@ $1 $2 not created"; cd "$root"; return; }
    cd "$d"; rm -f composer.lock
    php -r '$d=json_decode(file_get_contents("composer.json")); $d->conflict->{"lcobucci/jwt"}=getenv("L"); $d->require->{"se7enxweb/jwt"}=getenv("O"); file_put_contents("composer.json",json_encode($d,JSON_PRETTY_PRINT|JSON_UNESCAPED_SLASHES));'
    if composer update --dry-run --no-scripts --no-plugins --no-progress --ignore-platform-req='ext-*' > out.txt 2>&1; then echo "@@@ $1 $2 with $L and our $O|$php|YES"; show; else echo "@@@ $1 $2 with $L and our $O|$php|NO"; cut -c1-900 out.txt | head -60; fi; cd "$root"
}
five() { # our version: a project of one's own with the conflict line
    local d=$root/w/$RANDOM; mkdir "$d"; cd "$d"; export L=$1 O=$2
    php -r 'file_put_contents("composer.json",json_encode(["name"=>"local/project","require"=>["se7enxweb/jwt"=>getenv("O")],"conflict"=>["lcobucci/jwt"=>getenv("L")]],JSON_UNESCAPED_SLASHES));'
    if composer update --dry-run --no-progress --no-plugins --no-scripts --ignore-platform-req='ext-*' > out.txt 2>&1; then echo "@@@ own project with $L and our $O|$php|YES"; show; else echo "@@@ own project with $L and our $O|$php|NO"; cut -c1-500 out.txt | head -12; fi; cd "$root"
}
A='<4.3.2 || >=5.0 <5.6.3 || 5.7.0' B='<4.3.3 || >=5.0 <5.6.3 || >=5.7 <5.7.1'
for l in "$A" "$B"; do
    case $php in 8.*) tpl exponential-platform-legacy v3.3.44.24 "$l" '~4.3.2'; tpl exponential-platform-nexus v1.1.0.22 "$l" '~4.3.2';; esac
    case $php in 8.[2-9]) tpl exponential-platform-nexus v1.2.0.18 "$l" '~4.3.2';; esac
    five "$l" '^4.3'; five "$l" '~5.6.2'; five "$l" '~5.7.0'; five "$l" '^5.6'
done
exit 0
