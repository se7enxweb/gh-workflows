#!/usr/bin/env bash
# Asks Composer, with its security check on, whether the newest head of each line installs on this PHP version.
set -u
php=$1 root=$PWD
say() { echo "@@@ $*"; }
ask() { # name, command...
    local name=$1; shift
    if "$@" > out.txt 2>&1; then say "$name|$php|YES"; grep -cE 'Locking|Installing' out.txt; else say "$name|$php|NO"; sed 's/^/    /' out.txt | head -160; fi
}
get() { git clone -q --depth 1 --branch "$2" "https://github.com/se7enxweb/$1.git" "$3"; }
line() { # repository, branch, extra composer arguments
    local d=$root/w/$1-$2; [ -d "$d" ] || get "$1" "$2" "$d" || { say "$1 $2|$php|NO CLONE"; return; }
    cd "$d"; say "head $1 $2 $(git rev-parse HEAD)"; ask "$1 $2 ${3:-}" composer update --dry-run --no-scripts --no-progress --prefer-dist ${3:-}; cd "$root"
}
libs() { # branch, symfony version, twig version
    local d=$root/w/libs-$1; mkdir -p "$d"; cd "$d"; composer init -q --name=local/deps
    ask "exponential-platform-custom-tags-bundle $1" composer require --dry-run --no-progress "symfony/yaml:$2" "symfony/console:$2" "symfony/config:$2" "symfony/dependency-injection:$2" "symfony/http-kernel:$2" "symfony/translation:$2" "twig/twig:$3"; cd "$root"
}
remote() { # symfony version, extra arguments
    local d="$root/w/remote-$1${2:+-low}"; get layouts-remote-media 1.1 "$d"; cd "$d"; composer config extra.symfony.require "$1"
    ask "layouts-remote-media 1.1 symfony $1 ${2:-}" composer update --dry-run --no-scripts --no-progress --prefer-dist ${2:-}; cd "$root"
}
platform() { # line, version, core and user branch, schema branch, test-core branch, package
    local d="$root/w/platform-$1-$6"; mkdir -p "$d"; cd "$d"
    get doctrine-migrations "$1" migrations; get core "$3" core; get user "${7:-$3}" user; get doctrine-schema "$4" doctrine-schema; get test-core "$5" test-core
    sed -i "/'block-insecure' => false/d" migrations/.github/platform/prepare.php
    ! grep -n 'block-insecure' migrations/.github/platform/prepare.php || return
    local more=; [ "$6" = user ] && more="core:${8:-$2}"
    COMPOSER_ROOT_VERSION=$2 php migrations/.github/platform/prepare.php "$6" "$2" migrations doctrine-schema test-core $more
    cd "$6"; export COMPOSER_ROOT_VERSION=$2; [ "$6" = user ] || export COMPOSER_ROOT_VERSION=${8:-$2}
    [ "$php" != 7.4 ] || composer require --no-update 'se7enxweb/flysystem:^2.5.1' 'se7enxweb/jwt:4.3.1' 'se7enxweb/graphql-php:^14.11.12' 'se7enxweb/twig:~3.11.7'
    ask "doctrine-migrations $1 in $6" composer update --dry-run --no-scripts --no-progress
    unset COMPOSER_ROOT_VERSION; cd "$root"
}
user() { # package, version: what a project gets that requires only this release
    local d; for st in stable dev; do d=$root/w/user-${1##*/}-$2-$st; mkdir -p "$d"; cd "$d"; composer init -q --name=local/project; [ $st = stable ] || { composer config minimum-stability dev; composer config prefer-stable true; }
    ask "REQUIRED $1 $2 ($st)" composer require --dry-run --no-progress --no-scripts "$1:$2"; done; cd "$root"
}
project() { # package, version
    local d=$root/w/project-$2; composer create-project -q --no-install --no-scripts --no-plugins "$1" "$d" "$2" || { say "$1 $2|$php|NOT CREATED"; return; }
    cd "$d"; say "lock file shipped: $(ls composer.lock 2>/dev/null)"; ask "PROJECT $1 $2" composer update --dry-run --no-scripts --no-plugins --no-progress --ignore-platform-req='ext-*'; cd "$root"
}
mkdir -p w; composer --version; env | grep ^COMPOSER_
case $php in
    7.2) line flysystem 2.x; line flysystem 2.x --prefer-lowest ;;
    7.3) line flysystem 2.x; libs 3.x ^5.4 ^3.0
         composer global config --no-plugins allow-plugins.symfony/flex true; composer global require -q --no-scripts symfony/flex
         remote '~3.4.0'; remote '~5.3.0'; remote '~3.4.0' '--prefer-lowest --prefer-stable' ;;
    7.4) line flysystem 2.x; line ibexa-site-api 5.0; for b in 2.x; do libs $b ^3.4 ^2.12; done; for b in 3.x 4.x; do libs $b ^5.4 ^3.0; done
         platform 4.6 4.6.x-dev 4.6 4.6 4.6 core; platform 4.6 4.6.x-dev 4.6 4.6 4.6 user
         composer global config --no-plugins allow-plugins.symfony/flex true; composer global require -q --no-scripts symfony/flex; remote '~3.4.0'; remote '~5.3.0' ;;
    8.0) line flysystem 2.x; line ibexa-site-api 5.0; libs 2.x ^3.4 ^2.12; for b in 3.x 4.x; do libs $b ^5.4 ^3.0; done ;;
    8.1) line flysystem 2.x; for b in 5.0 5.1 5.2 5.3 5.4 6.0 6.1 6.2; do line ibexa-site-api $b; done; for b in 3.1 3.6; do line ibexa-search-extra $b; done
         libs 2.x ^3.4 ^2.12; for b in 3.x 4.x; do libs $b ^5.4 ^3.0; done ;;
    8.2) line ibexa-site-api 6.2; for b in 3.x 4.x; do libs $b ^5.4 ^3.0; done ;;
    8.3) for b in 3.x 4.x; do libs $b ^5.4 ^3.0; done; platform 4.6 4.6.x-dev 4.6 4.6 4.6 core; platform 4.6 4.6.x-dev 4.6 4.6 4.6 user
         platform 5.0 5.0.x-dev main 5.0 5.0 core 5.0 5.1.x-dev; platform 5.0 5.0.x-dev main 5.0 5.0 user 5.0 5.1.x-dev ;;
    8.4) for b in 3.x 4.x; do libs $b ^5.4 ^3.0; done ;;
    8.5) for b in 3.x 4.x; do libs $b ^5.4 ^3.0; done; platform 6.x 6.0.x-dev 6.x 6.x 6.0 core; platform 6.x 6.0.x-dev 6.x 6.x 6.0 user ;;
esac
m=se7enxweb/doctrine-migrations t=se7enxweb/exponential-platform-custom-tags-bundle n=se7enxweb/exponential-platform-nexus
case $php in
    7.3) user $t 3.0.0 ;;
    7.4) user $m 4.6.33.2; user $t 3.0.0; user $t 4.0.0 ;;
    8.1) user $t 3.0.0; user $t 4.0.0 ;;
    8.2) project $n v2.5.0.14; project $n 1.0.0.18 ;;
    8.3) user $m 4.6.33.2; user $m 5.0.11.2; user $t 3.0.0; user $t 4.0.0; project $n v2.5.0.14; project $n 1.0.0.18 ;;
    8.4) user $m 5.0.11.2; user $m 6.0.0.2; user $t 4.0.0 ;;
    8.5) user $m 6.0.0.2; user $t 3.0.0; user $t 4.0.0 ;;
esac
