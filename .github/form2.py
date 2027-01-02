# Sends one form of the demo like a visitor. Names no address in the public log, only what kind it is.
import html,http.cookiejar,re,sqlite3,sys,urllib.error,urllib.parse,urllib.request
mode,db=sys.argv[1:3]; B="http://127.0.0.1:8080"
if mode=="who":
    import os
    ship=set(re.findall(r"[\w.+-]+@[\w.-]+",open(sys.argv[4]).read())) if len(sys.argv)>4 and os.path.exists(sys.argv[4]) else set()
    L=[l.split() for l in open(sys.argv[3])]; print("form mails that reached the mail server:",len(L))
    for t in L: print("recipient:",", ".join("you@example.com" if x=="you@example.com" else "the fallback shipped in the template" if x in ship else "another address, not in that file" for x in t))
    sys.exit()
c=sqlite3.connect(db)
q=c.execute("""select distinct k.identifier,t.main_node_id,o.id from ezcontentclass k join ezcontentclass_attribute a on a.contentclass_id=k.id and a.version=0 and a.is_information_collector=1
 join ezcontentobject o on o.contentclass_id=k.id and o.status=1 join ezcontentobject_tree t on t.contentobject_id=o.id and t.node_id=t.main_node_id where k.version=0""").fetchall()
print("forms in the demo:",len(q)," kinds:",", ".join(sorted({x[0] for x in q})))
o=urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
def go(u,d=None,ajax=False):
    r=urllib.request.Request(u,urllib.parse.urlencode(d).encode() if d else None,{"X-Requested-With":"XMLHttpRequest","Referer":B+"/"} if ajax else {})
    try: r=o.open(r,timeout=180)
    except urllib.error.HTTPError as e: r=e
    return r.code,r.geturl(),r.read().decode("utf8","replace")
n0=c.execute("select count(*) from ezinfocollection").fetchone()[0]
at=lambda t,a: html.unescape(m.group(1)) if (m:=re.search(r'\b%s="([^"]*)"'%a,t)) else ""
for kind,node,cid in q:
  for p in ("/kontaktformular","/showcase/form-test","/content/location/%d"%node):
    s,u,b=go(B+p); F=[f for f in re.findall(r"<form.*?</form>",b,re.S) if "information_collection" in f or "_token" in f]
    print(kind,p,s,"forms",len(F))
    for f in F:
        d={}
        for t in re.findall(r"<(?:input|textarea|select|button)\b[^>]*>",f):
            n=at(t,"name"); y=at(t,"type")
            if not n: continue
            if y in("hidden","submit") or t.startswith("<button"): d[n]=at(t,"value")
            elif y in("checkbox","radio"): d.setdefault(n,at(t,"value") or "1")
            elif y=="file": pass
            elif y=="email" or "mail" in n.lower(): d[n]="visitor@example.com"
            elif t.startswith("<select"):
                v=[x for x in re.findall(r'<option[^>]*value="([^"]+)"',f[f.index(t):].split("</select>")[0])]; d[n]=v[0] if v else ""
            else: d[n]="12345" if re.search("phone|number|tel",n,re.I) else "Trial"
        a=at(re.match(r"<form[^>]*>",f).group(0),"action"); s2,u2,b2=go(urllib.parse.urljoin(u,a) if a else u,d,"ajax" in a)
        n=c.execute("select count(*) from ezinfocollection").fetchone()[0]; print("  form sent:",s2,"stored:",n-n0)
        if n>n0:
            print("form accepted: ok"); s3,u3,b3=go(B+"/_profiler/empty/search/results?limit=10&method=POST"); P=list(dict.fromkeys(re.findall(r"/_profiler/([0-9a-f]{6})",b3)))
            if sys.argv[3:]==["dev"]:
                hit=[t for t in P if "you@example.com" in go(B+"/_profiler/%s?panel=swiftmailer"%t)[2]]; print("the profiler shows the form's mail:","ok" if hit else "NO",s3,len(P)); sys.exit(not hit)
            print("no profiler in prod:","ok" if not P else "NO",s3); sys.exit(bool(P))
        print("  errors:",re.sub(r"<[^>]+>"," ",b2)[:0], len(re.findall("error",b2)))
print("form accepted: NO"); sys.exit(1)
