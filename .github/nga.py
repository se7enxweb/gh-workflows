# Signs in to the administration and opens its pages. Prints paths and statuses only.
import html,http.cookiejar,re,sys,urllib.error,urllib.parse,urllib.request
bad=0
def client():
    o=urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
    def go(u,d=None):
        try: r=o.open(u,urllib.parse.urlencode(d).encode() if d else None,timeout=240)
        except urllib.error.HTTPError as e: r=e
        b=r.read().decode("utf8","replace"); return (getattr(r,"status",None) or r.code),r.geturl(),b
    return go
def fields(b): return {html.unescape(m.group(1)):html.unescape(v.group(1) if (v:=re.search(r'value="([^"]*)"',t)) else "") for t in re.findall(r"<(?:input|button)[^>]*>",b) if (m:=re.search(r'name="([^"]+)"',t))}
for host in ("nga","edit"):
    B="http://%s.platform.cjw.demo.se7enx.com:8080"%host; g=client(); s,u,b=g(B+"/login"); f={k:v for k,v in fields(b).items() if k.startswith("_")}; f.update(_username="admin",_password="publish")
    if s!=200 or "_password" not in b: print(host,"login page",s,"FAILED"); bad=1; continue
    m=re.search(r'<form[^>]*action="([^"]*login_check[^"]*)"',b); s,u,b=g(urllib.parse.urljoin(B+"/login",html.unescape(m.group(1)) if m else "/login_check"),f); ok=s==200 and "logout" in b and "_password" not in b
    print(host,"sign-in",s,urllib.parse.urlparse(u).path,"ok" if ok else "FAILED"); bad|=not ok
    L=[]
    for h in re.findall(r'href="([^"#]+)"',b):
        v=urllib.parse.urlparse(urllib.parse.urljoin(u,html.unescape(h)))
        if v.netloc==urllib.parse.urlparse(B).netloc and not re.search(r"logout|/(assets|bundles|extension|design|var|share)/|\.(css|js|png|ico|svg|pdf)|/(delete|remove|switch)",v.path) and v.path not in L: L.append(v.path)
    for p in (["/"]+L if ok else ["/"])[:14]:
        s,u,b=g(B+p); k=s<500 and 'name="_password"' not in b; print(host,p[:80],s,"" if k else "FAILED"); bad|=not k
sys.exit(bool(bad))
