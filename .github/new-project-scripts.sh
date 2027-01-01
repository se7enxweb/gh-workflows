#!/usr/bin/env bash
# Creates a new project with all of Composer's scripts, as a visitor of the documentation does.
set -u
line=$1 export=$2 P=se7enxweb/exponential-platform-nexus
[ "$export" = yes ] && export DISABLE_V8_COMPILE_CACHE=1 NODE_OPTIONS=--openssl-legacy-provider
echo "node $(node --version), $(php -v | head -1), variables exported: $export"
if [ "$line" = 1.0 ]; then
    composer create-project --no-progress $P nexus dev-release-1.0.0.19 > out.txt 2>&1; rc=$?
else
    composer create-project --no-install --no-scripts $P nexus v2.5.0.14 > out.txt 2>&1; cd nexus
    composer require --no-update --no-plugins 'se7enxweb/client-common:^2.7.5.1'
    curl -sSf -o package.json https://raw.githubusercontent.com/$P/5ca2192dd24bfcc75a8204f1dcf9a716a51f89ae/package.json
    composer install --no-progress > ../out.txt 2>&1; rc=$?; cd ..
fi
echo "@@@ $line, variables exported: $export|ends with $rc"
grep -nE '^> |DONE|Compiled|ERROR|[Ee]rror|returned with' out.txt | cut -c1-220 | tail -60; echo ----; tail -45 out.txt | cut -c1-400
cd nexus 2>/dev/null && ls -d web/assets/* web/assets/build 2>/dev/null | head
exit 0
