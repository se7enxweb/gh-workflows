#!/usr/bin/env bash
# Asks Composer, with its security check on: does the bundle install in a project of one's own, and do the templates take the new jwt line?
set -u
php=$1 root=$PWD; mkdir -p w
show() { grep -E 'Locking (se7enxweb/(twig|jwt|exponential-platform-custom-tags-bundle|ezplatform-richtext|fieldtype-richtext)|twig/twig|lcobucci/jwt|lexik/jwt)' out.txt; }
own() { # name, requirements
    local d=$root/w/$RANDOM n=$1; shift; mkdir "$d"; cd "$d"; composer init -q --name=local/project --stability=stable
    if composer require --dry-run --no-progress --no-plugins --no-scripts --ignore-platform-req='ext-*' "$@" > out.txt 2>&1; then echo "@@@ $n|$php|YES"; show; else echo "@@@ $n|$php|NO"; cut -c1-900 out.txt | head -60; fi; cd "$root"
}
for b in 3.0 4.0; do
    [ "$php" = 7.3 ] && [ $b = 4.0 ] && continue
    c=se7enxweb/exponential-platform-custom-tags-bundle:^$b
    own "bundle ^$b alone" $c
    own "bundle ^$b with twig" $c 'se7enxweb/twig:^2.16.9 || ^3.11.9'
    own "bundle ^$b with jwt" $c 'se7enxweb/jwt:^3.4.7 || ^4.3.2'
    own "bundle ^$b with twig and jwt" $c 'se7enxweb/twig:^2.16.9 || ^3.11.9' 'se7enxweb/jwt:^3.4.7 || ^4.3.2'
done
tpl() { # package, version
    local d=$root/w/$RANDOM; composer create-project -q --no-install --no-scripts --no-plugins "se7enxweb/$1" "$d" "$2" || { echo "@@@ $1 $2 not created"; cd "$root"; return; }
    cd "$d"; rm -f composer.lock
    php -r '$d=json_decode(file_get_contents("composer.json")); $d->conflict->{"lcobucci/jwt"}="<4.3.2 || >=5.0 <5.6.3 || 5.7.0"; $d->require->{"se7enxweb/jwt"}="~4.3.2"; file_put_contents("composer.json",json_encode($d,JSON_PRETTY_PRINT|JSON_UNESCAPED_SLASHES));'
    if composer update --dry-run --no-scripts --no-plugins --no-progress --ignore-platform-req='ext-*' > out.txt 2>&1; then echo "@@@ $1 $2 with the new jwt line|$php|YES"; show; else echo "@@@ $1 $2 with the new jwt line|$php|NO"; cut -c1-900 out.txt | head -60; fi; cd "$root"
}
case $php in 8.*) tpl exponential-platform-legacy v3.3.44.24; tpl exponential-platform-nexus v1.1.0.22;; esac
case $php in 8.[2-9]) tpl exponential-platform-nexus v1.2.0.18;; esac
exit 0
