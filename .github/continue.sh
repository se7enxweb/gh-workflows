#!/usr/bin/env bash
# A project whose create-project stopped at the Redis client: one line changed, then composer install.
set -u; v=$1; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 DISABLE_V8_COMPILE_CACHE=1 NODE_OPTIONS=--openssl-legacy-provider "$@"; }
rm -f ~/.config/composer/auth.json ~/.composer/auth.json
c composer create-project se7enxweb/exponential-platform-nexus:$v nexus > out.txt 2>&1 < /dev/null; echo "@@@ $v|create-project ends with $?"
grep -E 'Predis|no redis' out.txt | head -3 | cut -c1-200; cd nexus || exit 1
sed -i 's/^\(    profiler_storage_driver:\) predis$/\1 phpredis/' app/config/default_parameters.yml; grep -n '^    profiler_storage_driver' app/config/default_parameters.yml
c composer install > ../out.txt 2>&1 < /dev/null; rc=$?; echo "@@@ $v|composer install ends with $rc"; grep -E '^> |returned with|advisories' ../out.txt | cut -c1-160; [ $rc = 0 ] || tail -40 ../out.txt | cut -c1-400
ls -l web/assets/app/build*/entrypoints.json; c php bin/console about > ../out.txt 2>&1; r2=$?; echo "@@@ $v|console ends with $r2"; exit $((rc+r2))
