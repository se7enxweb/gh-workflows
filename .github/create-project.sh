#!/usr/bin/env bash
# Creates a new project from a release branch with all of Composer's scripts and the two variables of the asset build.
set -u
branch=$1 php=$2
export DISABLE_V8_COMPILE_CACHE=1 NODE_OPTIONS=--openssl-legacy-provider
echo "node $(node --version), $(php -v | head -1)"
composer create-project --no-progress se7enxweb/exponential-platform-nexus nexus "$branch" > out.txt 2>&1; rc=$?
echo "@@@ create-project $branch|$php|ends with $rc"
grep -E 'Installing se7enxweb/exponential-platform-nexus|Cloning|^> |DONE|returned with' out.txt | cut -c1-200; [ $rc = 0 ] || tail -60 out.txt | cut -c1-500
exit $rc
