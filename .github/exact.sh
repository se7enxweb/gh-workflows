#!/usr/bin/env bash
# Types the documented command in an empty environment: no variable of the workflow, of setup-php or of GitHub reaches Composer.
set -u
package=$1 version=$2 before=${3:-}
{ [ -z "$before" ] || echo "$before"; echo "composer create-project se7enxweb/$package:$version project"; } > note.sh
cat note.sh; echo "node $(node --version), $(php -v | head -1), $(composer --version 2>/dev/null)"
rm -f ~/.config/composer/auth.json ~/.composer/auth.json 2>/dev/null
start=$SECONDS
env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 bash -e note.sh > out.txt 2>&1 < /dev/null; rc=$?
echo "@@@ $package $version ends with $rc after $((SECONDS-start)) s"
grep -vE 'is abandoned' out.txt | grep -E '^> |DONE|returned with|error occurred|advisories' | cut -c1-200
[ $rc = 0 ] || grep -vE 'is abandoned' out.txt | tail -45 | cut -c1-500
[ -d project/vendor ] && echo "packages: $(ls -d project/vendor/*/* | wc -l)"
find project -name entrypoints.json -not -path '*/node_modules/*' -not -path '*/vendor/*' -exec ls -l {} + 2>/dev/null
exit $rc
