#!/usr/bin/env bash
# Searches the published archives of packages for code that converts requests between PSR-7 and HttpFoundation.
# Nothing is installed or run. A hit does not prove that a project uses the code.
set -u
what='HttpFoundationFactory|PsrHttpFactory|DiactorosFactory|PsrServerMessageListener|PsrServerRequestResolver|PsrResponseListener'
mkdir -p a; n=0 bad=0
one() {
    read -r name version url <<< "$1"; f=a/$(echo "$name-$version" | tr '/ ' '__').zip
    curl -sSfL --retry 3 -H "Authorization: Bearer $GH_TOKEN" -o "$f" "$url" || { echo "NOT READ $name $version"; return; }
    python3 - "$f" "$name" "$version" "$what" <<'P'
import re,sys,zipfile
f,n,v,w=sys.argv[1:]; w=re.compile(w)
for i in zipfile.ZipFile(f).infolist():
    if i.file_size<2000000 and re.search(r"\.(php|ya?ml|xml|inc)$",i.filename):
        for k,l in enumerate(zipfile.ZipFile(f).read(i).decode("utf-8","replace").split("\n"),1):
            if w.search(l): print("HIT",n,v,i.filename.split("/",1)[-1]+":%d"%k,l.strip()[:170])
P
    rm -f "$f"; echo "READ $name $version"
}
export -f one; export what
xargs -a .github/sources.txt -d '\n' -P 6 -I{} bash -c 'one "$1"' _ {} > out.txt 2>&1
grep '^HIT' out.txt | sort; echo "read: $(grep -c '^READ' out.txt), not read: $(grep -c '^NOT READ' out.txt)"; grep '^NOT READ' out.txt | head -40
