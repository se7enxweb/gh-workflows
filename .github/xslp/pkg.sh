#!/usr/bin/env bash
# The tests of the package in a project, first with the published files, then with the corrected ones.
set -u; here=$PWD; b=$1 project=$2 fake=$3; fail=0; say() { echo "@@@ tests $b $(php -r 'echo PHP_VERSION;')|$*"; }
for d in package fixed; do mkdir $d; curl -fsSL "https://codeload.github.com/se7enxweb/ezplatform-xmltext-fieldtype/tar.gz/refs/heads/$b" | tar xz -C $d --strip-components=1 || exit 1; sed -i 's#"name": "ezsystems/#"name": "se7enxweb/#' $d/composer.json; done
\cp -r ".github/xslp/full-$b/." fixed/; sed -i 's#"name": "ezsystems/#"name": "se7enxweb/#' fixed/composer.json
export COMPOSER_NO_INTERACTION=1 SYMFONY_DEPRECATIONS_HELPER='max[total]=999999'
php -r 'exit(PHP_VERSION_ID >= 80000 ? 0 : 1);' && [ "$b" = 1.9.x ] && export COMPOSER_IGNORE_PLATFORM_REQ=php+
composer create-project --no-install --no-scripts --no-progress "se7enxweb/exponential-platform-legacy:$project" project > o.txt 2>&1 || { tail -20 o.txt; exit 1; }
cd project; DEV='phpunit/phpunit:^8.5||^9.6 matthiasnoback/symfony-dependency-injection-test:^4.0'; [ "$b" = 1.9.x ] && php -r 'exit(PHP_VERSION_ID < 80000 ? 0 : 1);' && DEV='phpunit/phpunit:^7.5 matthiasnoback/symfony-dependency-injection-test:^3.1' # the test class of its kernel needs these, and PHP 7
composer config repositories.package "{\"type\":\"path\",\"url\":\"../package\",\"options\":{\"symlink\":false,\"versions\":{\"se7enxweb/ezplatform-xmltext-fieldtype\":\"$fake\"}}}"
composer require --no-update "se7enxweb/ezplatform-xmltext-fieldtype:$fake" > /dev/null 2>&1; composer require --dev --no-update $DEV > /dev/null 2>&1
composer update --no-scripts --no-progress > ../o.txt 2>&1 || { say "composer update FAILED"; tail -40 ../o.txt; exit 1; }
say "installed $(composer show se7enxweb/ezplatform-xmltext-fieldtype | grep ^versions), $(ls -d vendor/*/ezplatform-xmltext-fieldtype)"
t() { php vendor/phpunit/phpunit/phpunit --no-configuration --bootstrap vendor/autoload.php "../fixed/tests/$1" > ../t.txt 2>&1; local r=$?; say "$2 ${1##*/}: exit $r, $(grep -E '^(OK|Tests:|FAILURES|ERRORS)' ../t.txt | tail -1)"; [ "$3" = show ] && [ $r != 0 ] && { grep -vE '^\s*$' ../t.txt | head -90 | cut -c1-300; }; return $r; }
t bundle/DependencyInjection/StylesheetsTest.php "published files:" quiet && { say "the new test does not notice the fault"; fail=1; }
\cp -r ../fixed/. vendor/se7enxweb/ezplatform-xmltext-fieldtype/
composer dump-autoload > /dev/null 2>&1
for f in bundle/DependencyInjection/StylesheetsTest.php lib/FieldType/Converter/Html5Test.php lib/FieldType/Converter/CompleteTextTest.php lib/FieldType/Converter/CustomTagDefinitionTest.php lib/FieldType/Converter/SpaceBetweenWordsTest.php bundle/Command/CheckOptionTest.php lib/FieldType/UnreadableFieldTest.php bundle/Command/ConvertXmlTextToRichTextCommandTest.php bundle/DependencyInjection/Configuration/Parser/FieldType/XmlTextTest.php; do
    [ -f "../fixed/tests/$f" ] || { say "no $f"; continue; }
    [ "$b" = 1.9.x ] && [ "${f##*/}" = XmlTextTest.php ] && php -r 'exit(PHP_VERSION_ID >= 80000 ? 0 : 1);' && { say "XmlTextTest.php is not run: the test class of its kernel needs PHPUnit 7"; continue; }
    t "$f" "corrected files:" show || fail=1
done
[ $fail = 0 ] && say "ALL OK" || say "NOT OK"; exit $fail
