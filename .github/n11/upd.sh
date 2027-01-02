#!/usr/bin/env bash
# A project of Nexus 1.1.0.22 is updated with the commands of the notes; then its forms are used.
set -u; here=$PWD; v=$1; own=a8b3b506728119e43b46ecc652f5cbf218139f45; fail=0; say() { echo "@@@ update $v|$*"; }; c() { env -i HOME="$HOME" PATH="$PATH" LANG=C.UTF-8 "$@"; }
g() { # GraphQL answers, and its limit for conflicting fields works
    say "graphql, a query: $(curl -s -m 120 -H 'Content-Type: application/json' -d '{"query":"{ __typename }"}' "$1/graphql" | cut -c1-120)"
    python3 -c "import json; print(json.dumps({'query':'{'+' '.join('x:__type(name:\"T%d\"){name}'%i for i in range(300))+'}'}))" > "$here/q.json"
    say "graphql, 300 conflicting fields: $(curl -s -m 120 -H 'Content-Type: application/json' -d @"$here/q.json" "$1/graphql" | grep -oE 'Field (conflict|comparison work) limit reached[^"]*' | head -1 | sed 's/^$/NO LIMIT/')"
}
step() { local n=$1; shift; if "$@" > "$here/step.txt" 2>&1 < /dev/null; then say "$n: ok"; else say "$n: FAILED"; tail -40 "$here/step.txt" | cut -c1-500; fail=1; return 1; fi; }
step "create-project v1.1.0.22" c composer create-project se7enxweb/exponential-platform-nexus:v1.1.0.22 nexus || exit 1
cd nexus
printf 'APP_ENV=prod\nSERVER_ENVIRONMENT=dev\nAPP_SECRET=%s\nDATABASE_URL="sqlite:///%%kernel.project_dir%%/var/data_prod.db"\nMESSENGER_TRANSPORT_DSN=sync://\nMAILER_DSN=smtp://127.0.0.1:25\nMAIL_FROM=sender@example.com\nMAIL_TO=setting@example.com\n' "$(openssl rand -hex 32)" > .env.local
sed -i -e "s/collected_info_sender: .*/collected_info_sender: '%env(MAIL_FROM)%'/" -e "s/collected_info_recipient: .*/collected_info_recipient: '%env(MAIL_TO)%'/" config/app/server/dev/app.yaml
curl -fsSL -o data/sqlite/media_data.sql "https://raw.githubusercontent.com/se7enxweb/exponential-platform-nexus/$own/data/sqlite/media_data.sql" || { say "data FAILED"; exit 1; }
step "exponential:install" c php bin/console exponential:install exponential-media --no-interaction || exit 1
# ---- GraphQL alone, in a copy of the unchanged project: the command with and without the line in composer.json
\cp -r ../nexus ../copy; cd ../copy
ver() { c php -r 'require "vendor/autoload.php"; echo Composer\InstalledVersions::getPrettyVersion("se7enxweb/graphql-php");'; }
say "graphql-php alone: before $(ver)"
step "graphql-php alone: the command, composer.json unchanged" c composer update se7enxweb/graphql-php --no-interaction; grep -iE "nothing to|upgrading" "$here/step.txt" | head -3 | while read -r l; do say "graphql-php alone: $l"; done
say "graphql-php alone: after the command $(ver)"
sed -i '/^ *"se7enxweb\/exponential-graphql": "\*",$/d' composer.json; say "graphql-php alone: changed: $(diff ../nexus/composer.json composer.json | tr '\n' ' ')"
step "graphql-php alone: the command, line removed" c composer update se7enxweb/graphql-php --no-interaction
grep -E "^ +- (Upgrading|Installing|Removing|Downgrading)" "$here/step.txt" | sort -u | while read -r l; do say "graphql-php alone: $l"; done
say "graphql-php alone: installed after it $(ver)"; [ "$(ver)" = v0.13.16 ] || fail=1
c php -S 127.0.0.1:8090 -t public public/index.php > ../copy.log 2>&1 & pid=$!
sleep 4; g http://127.0.0.1:8090; kill $pid; cd ../nexus
step "yarn install" c yarn install --non-interactive; step "site theme" c yarn build:prod; step "yarn ez" c yarn ez
\cp composer.lock ../old.lock
dump() { python3 -c "import sqlite3,hashlib; d=sqlite3.connect('var/data_prod.db'); l=list(d.iterdump()); print(len(l),'statements',hashlib.sha256('\\n'.join(l).encode()).hexdigest()[:16])"; }
db=$(dump); say "database before the update: $db"
# ---- the notes: the lines of composer.json, then the commands
python3 - <<'EOF'
import json,re
p="composer.json"; s=open(p).read()
for k,b in (("se7enxweb/twig","~3.19.6"),("twig/intl-extra","<3.19.4 || >=3.20 <3.32.1"),("twig/twig","<3.19.4 || >=3.20 <3.32.1"),("lcobucci/jwt","<4.3.3 || >=5.0 <5.6.3 || >=5.7 <5.7.1")):
    i=s.index('"conflict"') if k!="se7enxweb/twig" else 0
    t,n=re.subn('("%s": )"[^"]*"'%re.escape(k),lambda m:m[1]+'"%s"'%b,s[i:],count=1); assert n==1,k; s=s[:i]+t
a='        "se7enxweb/exponential-graphql": "*",\n'; assert s.count(a)==1; s=s.replace(a,"") # graphql-php replaces it itself since 0.13.15
json.loads(s); open(p,"w").write(s)
EOF
step "composer update of the notes" c composer update $(for p in information-collection-bundle site-bundle bcwebsitestatistics exponential-velocity eztags tagsbundle ezplatform-kernel doctrine-dbal-schema graphql-php flysystem exponential-platform-custom-tags-bundle ezplatform-xmltext-fieldtype synergy twig jwt; do echo se7enxweb/$p; done) --no-interaction || exit 1
python3 - ../old.lock composer.lock <<'EOF' | sed "s/^/@@@ update $v|/"
import json,sys
a,b=[{p['name']:(p['version'],(p.get('source') or p.get('dist') or {}).get('reference','')[:8]) for k in('packages','packages-dev') for p in json.load(open(f))[k]} for f in sys.argv[1:]]
for n in sorted(set(a)|set(b)):
    if a.get(n)!=b.get(n): print('package',n,a.get(n),'->',b.get(n))
EOF
step "yarn ez after the update" c yarn ez; step "cache:clear" c php bin/console cache:clear || exit 1
say "database after the update: $(dump)"; [ "$db" = "$(dump)" ] && say "database unchanged by the update" || { say "database CHANGED by the update"; fail=1; }
say "tables: $(c php bin/console ngsite:database:create-tables 2>/dev/null | tr -s ' \n' ' ' | cut -c1-300)"
say "keys: $(c php bin/console exponential:sqlite:repair-keys 2>/dev/null | tr -s ' \n' ' ' | cut -c1-400)"
say "keys, apply: $(c php bin/console exponential:sqlite:repair-keys --apply --no-interaction 2>/dev/null | tr -s ' \n' ' ' | cut -c1-400)"
say "keys, again: $(c php bin/console exponential:sqlite:repair-keys 2>/dev/null | tr -s ' \n' ' ' | cut -c1-300)"
sudo python3 "$here/.github/f11/sink3.py" "$here/rcpt.txt" > "$here/sink.txt" 2>&1 &
c php -S 127.0.0.1:8080 -t public public/index.php > ../server.log 2>&1 &
sleep 4
g http://127.0.0.1:8080
t() { python3 "$here/.github/f11/f11.py" "$1" var/data_prod.db "$here/rcpt.txt" > ../t.txt 2>&1 || fail=1; while read -r l; do say "$1: $l"; done < ../t.txt; }
t forms; t refuse; t more; t file; t rules
for u in / /adminui/login /legacy_admin/user/login; do say "page $u: $(curl -s -L -m 120 -o "$here/p.html" -w '%{http_code}' http://127.0.0.1:8080$u), Google: $(grep -ciE 'googletagmanager|google-analytics' "$here/p.html")"; done
[ $fail = 0 ] && say "ALL OK" || { say "NOT OK"; tail -20 ../server.log | cut -c1-300; }; exit $fail
