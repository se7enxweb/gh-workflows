# The sign-in listener of the administration: published (red expected), then corrected (green expected), in a real project.
set -u; v=$1 new=$PWD/.github/$2; t=$PWD/.github/SecurityListenerTest.php
composer create-project "$v" p --no-scripts --no-interaction > out.txt 2>&1 || { tail -40 out.txt; exit 1; }
curl -sSLo phpunit https://phar.phpunit.de/phpunit-9.6.phar
f=$(find p/vendor -path '*bundle/EventListener/SecurityListener.php' -path '*admin-ui*' | head -1); echo "@@@ $v|$f|$(php -v | head -1 | cut -c1-12)"
run() { php -d error_reporting=8191 phpunit --no-configuration --bootstrap p/vendor/autoload.php --testdox "$t" > u.txt 2>&1; echo "@@@ $v|$1: ends with $?, $(grep -E '^(OK|Tests:)' u.txt)"; grep -vE '^\s*$' u.txt | head -60 | cut -c1-200; }
run published; cp "$new" "$f"; php -l "$f"; run corrected; export SYMFONY_DEPRECATIONS_HELPER=disabled; run 'corrected, deprecation notices not counted'; grep -q '^OK' u.txt
