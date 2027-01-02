#!/usr/bin/env bash
# The packages of the next Nexus 1.1, then the Quick Start of its README line by line.
set -u; here=$PWD; v=$1; fail=0; say() { echo "@@@ $v|$*"; }
say "memory_limit $(php -r 'echo ini_get("memory_limit");'), COMPOSER_NO_AUDIT=${COMPOSER_NO_AUDIT:-unset}"
R=https://github.com/se7enxweb/exponential-platform-nexus.git
git clone -q -b 1.1.0.x --depth 1 $R lock && cd lock || exit 1
\cp composer.lock ../before.lock
export COMPOSER_MEMORY_LIMIT=-1 # only for making the lock file
composer install --no-scripts --no-interaction --no-progress > ../lock.txt 2>&1 || { say "install from the lock FAILED"; tail -20 ../lock.txt; exit 1; }
\cp -r "$here/.github/n11/over/." . # the files of the release; composer.json has its new constraints
say "$(composer --version | head -1)"
P="information-collection-bundle site-bundle bcwebsitestatistics exponential-velocity eztags tagsbundle ezplatform-kernel doctrine-dbal-schema graphql-php flysystem exponential-platform-custom-tags-bundle ezplatform-xmltext-fieldtype synergy"
composer update $(for p in $P; do echo se7enxweb/$p; done) --no-scripts --no-interaction --no-progress > ../lock.txt 2>&1 || { say "update FAILED"; tail -40 ../lock.txt; exit 1; }
say "changed in the project by the update: $(git status --porcelain | tr '\n' ' ')"
python3 - ../before.lock composer.lock <<'EOF' | sed "s/^/@@@ $v|/"
import json,sys
a,b=[{p['name']:(p['version'],(p.get('source') or p.get('dist') or {}).get('reference','')[:8]) for k in('packages','packages-dev') for p in json.load(open(f))[k]} for f in sys.argv[1:]]
for n in sorted(set(a)|set(b)):
    if a.get(n)!=b.get(n): print('package',n,a.get(n),'->',b.get(n))
EOF
composer validate --no-check-publish 2>&1 | head -4 | sed "s/^/@@@ $v|validate: /"
composer audit --locked --abandoned=ignore > ../a.txt 2>&1 && say "audit: clean" || { say "audit: REPORTS"; grep -E 'Package|Advisory ID|CVE|Title' ../a.txt; fail=1; }
# which of the exceptions are still needed with these packages
python3 - <<'EOF'
import json
s=json.load(open("composer.json")); s["config"].get("policy",{}).pop("advisories",None); s["config"]["audit"]={}; import os; os.makedirs("../bare",exist_ok=True); json.dump(s,open("../bare/composer.json","w"))
EOF
\cp composer.lock ../bare/; (cd ../bare && composer audit --locked --abandoned=ignore --format=json 2>/dev/null | python3 -c "
import json,sys
t=sys.stdin.read(); d=json.loads(t[t.index('{'):])['advisories']; print('advisories without the exceptions:',len(d),'packages')
for n,l in (d.items() if isinstance(d,dict) else ()):
    for a in (l.values() if isinstance(l,dict) else l): print('exception needed',n,a['advisoryId'])") | sed "s/^/@@@ $v|/"
[ "$v" = 8.3 ] && { echo "LOCK-BEGIN"; gzip -9c composer.lock | base64 -w 3000; echo "LOCK-END"; }
unset COMPOSER_MEMORY_LIMIT
cd "$here"
# --- the README
python3 - lock/README.md > steps.txt <<'EOF'
import re,sys
s=open(sys.argv[1]).read(); print(re.search(r"## Quick Start\n\n```bash\n(.*?)```",s,re.S)[1],end="")
EOF
n=""
(. ~/.nvm/nvm.sh && nvm install 20) > "$here/o.txt" 2>&1 && say "Node.js 20 installed with nvm" || { say "nvm install 20 FAILED"; tail -5 "$here/o.txt"; }
while IFS= read -r line <&9; do
    case "$line" in "") continue;; \#\ [0-9]*) n="${line#\# }"; continue;; \#*) continue;; esac
    case "$line" in
        "git clone git@"*) line="${line/git@github.com:/https://github.com/}";;
        "symfony server:start"*) break;;
    esac
    eval "$line" > "$here/o.txt" 2>&1 < /dev/null; r=$?
    if [ $r = 0 ]; then say "ok   [$n] $line"; else say "FAILED ($r) [$n] $line"; tail -25 "$here/o.txt" | cut -c1-400; fail=1; fi
    grep -iE 'warning|deprecated' "$here/o.txt"  | sort | uniq -c | sort -rn | head -3 | cut -c1-260 | while read -r x; do say "     says: $x"; done
    case "$line" in
        "git checkout 1.1.0.x") \cp -r "$here/.github/n11/over/." .; \cp "$here/lock/composer.lock" .; say "the files of the release are in place: $(git status --porcelain | tr '\n' ' ')";;
        "sed -e "*"> .env.local") sed -i "s/^APP_SECRET=.*/APP_SECRET=$(openssl rand -hex 32)/" .env.local; say "APP_SECRET set, $(grep -E '^(APP_ENV|DATABASE_URL|MAILER_DSN)=' .env.local | tr '\n' ' ')";;
    esac
done 9< steps.txt
say "node $(node -v) yarn $(yarn -v 2>/dev/null | tail -1)"
start() { (php "$@" -S 127.0.0.1:8000 -t public public/index.php > "$here/server.log" 2>&1; echo "server ended with $?" >> "$here/server.log") & sleep 4; }
say "opcache: $(php -i | grep -E '^opcache\.(enable|enable_cli|jit|jit_buffer_size) ' | tr '\n' ';')"
# the first two pages with an empty cache: with PHP's own memory limit, without JIT, and with the limit INSTALL.md asks for
try() { # name, options
    local n=$1; shift; php bin/console cache:clear > /dev/null 2>&1; start "$@"; local a b; a=$(curl -s -m 180 -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/); b=$(curl -s -m 180 -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/adminui/login); sleep 1
    say "first pages, $n: / $a, /adminui/login $b, $(grep 'server ended' "$here/server.log" || echo 'server running')"
    grep -E "Fatal|server ended" "$here/server.log" | sed "s#$PWD/##g" | sort -u | while read -r l; do say "     log: $l"; done
    pkill -f "127.0.0.1:8000 -t public"; sleep 2
}
try "memory_limit 128M" -d memory_limit=128M
try "memory_limit 128M, no JIT" -d memory_limit=128M -d opcache.jit=disable -d opcache.jit_buffer_size=0
try "memory_limit 256M" -d memory_limit=256M
php bin/console cache:clear > /dev/null 2>&1; start -d memory_limit=256M
for u in / /adminui/login /adminui/ /ngadminui/ /legacy_admin/user/login /api/ezp/v2/ /graphql /adminui/nglayouts/admin /adminui/nglayouts/app; do
    c=$(curl -s -L -m 180 -c "$here/j" -b "$here/j" -o "$here/p.html" -w '%{http_code} after %{num_redirects} redirects' "http://127.0.0.1:8000$u"); t=$(grep -oiE 'googletagmanager\.com/[a-z.]+|google-analytics\.com|\b(UA-[0-9]{4,}|G-[A-Z0-9]{8,}|GTM-[A-Z0-9]{5,})' "$here/p.html" | sort | uniq -c | awk '{print $1" x "substr($2,1,4)"..."}' | tr '\n' ' ')
    say "page $u: $c, $(wc -c < "$here/p.html") bytes, title $(grep -oiE '<title>[^<]{0,70}' "$here/p.html" | head -1 | cut -c8-), Google: ${t:-none}"
done
g() { # GraphQL answers, and its limit for conflicting fields works
    say "graphql, a query: $(curl -s -m 120 -H 'Content-Type: application/json' -d '{"query":"{ __typename }"}' "$1/graphql" | cut -c1-120)"
    python3 -c "import json; print(json.dumps({'query':'{'+' '.join('x:__type(name:\"T%d\"){name}'%i for i in range(300))+'}'}))" > "$here/q.json"
    say "graphql, 300 conflicting fields: $(curl -s -m 120 -H 'Content-Type: application/json' -d @"$here/q.json" "$1/graphql" | grep -oE 'Field (conflict|comparison work) limit reached[^"]*' | head -1 | sed 's/^$/NO LIMIT/')"
}
g http://127.0.0.1:8000
# sign-in to the administration
tok=$(curl -s -m 180 -c "$here/k" http://127.0.0.1:8000/adminui/login | grep -oE 'name="_csrf_token"[^>]*value="[^"]*"' | sed -E 's/.*value="([^"]*)"/\1/')
say "sign-in: $(curl -s -L -m 300 -c "$here/k" -b "$here/k" -o "$here/p.html" -w '%{http_code} %{url_effective}' --data-urlencode "_username=admin" --data-urlencode "_password=publish" --data-urlencode "_csrf_token=$tok" http://127.0.0.1:8000/adminui/login_check), title $(grep -oiE '<title>[^<]{0,70}' "$here/p.html" | head -1 | cut -c8-)"
say "errors in the log: $(cat var/log/*.log 2>/dev/null | grep -E '\.(CRITICAL|ERROR|ALERT)' | grep -v NotFoundHttp | sed -E 's/^\[[^]]*\] //; s/[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+/(address)/g' | cut -c1-260 | sort | uniq -c | sort -rn | head -5 | tr '\n' '|')"
say "server at the end: $(grep 'server ended' "$here/server.log" || echo running)"; grep -q "server ended" "$here/server.log" && fail=1
say "sqlite keys: $(php bin/console exponential:sqlite:repair-keys 2>/dev/null | tr -s ' \n' ' ' | cut -c1-300)"
php bin/console exponential:sqlite:repair-keys 2>/dev/null | grep -q mandatory && { say "the new project needs a repair"; fail=1; }
[ $fail = 0 ] && say "ALL OK" || say "NOT OK"; exit $fail
