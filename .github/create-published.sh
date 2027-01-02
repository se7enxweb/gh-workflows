#!/usr/bin/env bash
# Creates a new project from Packagist with exactly the two lines of the release notes.
set -u
version=$1
echo "node $(node --version), $(php -v | head -1), $(composer --version)"
printf 'export DISABLE_V8_COMPILE_CACHE=1 NODE_OPTIONS=--openssl-legacy-provider\ncomposer create-project se7enxweb/exponential-platform-nexus:%s nexus\n' "$version" > note.sh
cat note.sh
bash -e note.sh > out.txt 2>&1 < /dev/null; rc=$?
echo "@@@ create-project $version ends with $rc"
grep -E 'Installing se7enxweb/exponential-platform-nexus|Cloning|^> |DONE|returned with|advisor|abandoned' out.txt | cut -c1-200; [ $rc = 0 ] || tail -60 out.txt | cut -c1-500
[ -d nexus/vendor ] && echo "packages in vendor: $(composer show -d nexus 2>/dev/null | wc -l)"
echo "entrypoints:"; find nexus/web/assets nexus/public/assets -name entrypoints.json -not -path '*/node_modules/*' -exec ls -l {} + 2>/dev/null
composer audit -d nexus --abandoned=ignore 2>&1 | tail -3 | cut -c1-300
exit $rc
