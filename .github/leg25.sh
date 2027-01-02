#!/usr/bin/env bash
# Platform Legacy 2.5 with SQLite set in app/config/parameters.yml, as its guide describes: as published, then with one line changed.
set -u; v=$1; here=$PWD; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 ${SE:+SYMFONY_ENV=$SE} ${DP:+DATABASE_DRIVER=$DP} "$@"; }; SE= DP=
rm -f ~/.config/composer/auth.json ~/.composer/auth.json
c composer create-project se7enxweb/exponential-platform-legacy:$v site > out.txt 2>&1 < /dev/null; rc=$?; echo "@@@ $v|create-project ends with $rc"; [ $rc = 0 ] || { tail -30 out.txt | cut -c1-300; exit 1; }
cd site; cp app/config/parameters.yml ../shipped.yml
t() { # name
    for SE in dev prod; do
        c php bin/console cache:clear > ../o.txt 2>&1 < /dev/null || { echo "@@@ $v|$1|$SE|cache:clear FAILED"; tail -12 ../o.txt | cut -c1-300; continue; }
        if c php -d memory_limit=-1 bin/console ezplatform:install exponential-oss > ../o.txt 2>&1 < /dev/null; then echo "@@@ $v|$1|$SE|ezplatform:install ok, file: $(ls var/*.db 2>/dev/null | tr '\n' ' ')"; else echo "@@@ $v|$1|$SE|ezplatform:install FAILED"; grep -v '^ *$' ../o.txt | tail -6 | cut -c1-300; fi
    done; SE=; for f in var/*.db; do [ -f "$f" ] && mv "$f" "../$RANDOM.db"; done; }
set_() { cp ../shipped.yml app/config/parameters.yml; sed -i -e 's/^    env(DATABASE_DRIVER): .*/    env(DATABASE_DRIVER): pdo_sqlite/' -e 's/^    env(DATABASE_CHARSET): .*/    env(DATABASE_CHARSET): utf8/' app/config/parameters.yml; }
DP=pdo_sqlite; t "driver in the environment"; DP=
set_; t "driver in parameters.yml, as published"
python3 - <<'P'
p="app/config/env/generic.php"; s=open(p).read(); a="$container->getParameter('env(DATABASE_DRIVER)')"; assert s.count(a)==1
open(p,"w").write(s.replace(a,"$container->getParameterBag()->all()['env(DATABASE_DRIVER)'] ?? ''"))
P
t "driver in parameters.yml, one line changed"
echo "    env(DATABASE_PATH): $here/site/var/own.db" >> app/config/parameters.yml; t "driver and path in parameters.yml, one line changed"
exit 0
