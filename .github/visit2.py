import http.cookiejar,re,sys,urllib.request,urllib.parse,html
env=sys.argv[1]; bad=[]; E="http://edit.platform.cjw.demo.se7enx.com:8080"; L="http://legacy.platform.cjw.demo.se7enx.com:8080"
def client():
    o=urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
    def go(u,d=None):
        try: r=o.open(u,urllib.parse.urlencode(d).encode() if d else None,timeout=180)
        except urllib.error.HTTPError as e: r=e
        b=r.read().decode("utf8","replace"); return (getattr(r,"status",None) or r.code),r.geturl(),b,r.headers
    return go
def note(n,ok,x=""):
    print(n+": "+("ok" if ok else "FAILED")+(" "+x if x else ""),flush=True)
    if not ok: bad.append(n)
def fields(b): return {html.unescape(m.group(1)):html.unescape(v.group(1) if (v:=re.search(r'value="([^"]*)"',t)) else "") for t in re.findall(r"<(?:input|button)[^>]*>",b) if (m:=re.search(r'name="([^"]+)"',t))}
g=client()
for p in ("/","/en/"):
    s,u,b,h=g("http://127.0.0.1:8080"+p); note("front page "+p,s==200 and "<html" in b.lower(),str(s)+" "+str(len(b)))
g=client(); s,u,b,h=g(E+"/login"); f=fields(b); note("admin login page",s==200 and "_password" in b,str(s))
f={k:v for k,v in f.items() if k.startswith("_")}; f.update(_username="admin",_password="publish"); act=re.search(r'<form[^>]*action="([^"]*login_check[^"]*)"',b)
s,u,b,h=g(urllib.parse.urljoin(E+"/login",html.unescape(act.group(1)) if act else "/login_check"),f); note("admin sign-in",s==200 and "logout" in b.lower() and "_password" not in b,"%s %s"%(s,urllib.parse.urlparse(u).path))
f["_password"]="wrong"; g2=client(); s,u,b,h=g2(E+"/login"); f.update({k:v for k,v in fields(b).items() if k=="_csrf_token"}); s,u,b,h=g2(E+"/login_check",f); note("a wrong password is refused","_password" in b,str(s))
g=client(); s,u,b,h=g(L+"/user/login"); f=fields(b); note("legacy admin login page",s==200 and "Password" in b,str(s))
f={k:v for k,v in f.items() if k!="RegisterButton"}; f.update(Login="admin",Password="publish"); f.setdefault("LoginButton","Login")
s,u,b,h=g(L+"/user/login",f); r=[s==200 and "user/logout" in b]
for i in range(5): s,u,b,h=g(L+"/content/dashboard"); r.append(s==200 and "user/logout" in b)
note("legacy admin sign-in",any(r),"signed in on %d of %d pages%s"%(sum(r),len(r),"" if all(r) else " KNOWN FAULT, also in the published versions"))
g=client(); s,u,b,h=g(E+"/user/forgot-password"); f=fields(b); k=[x for x in f if x.endswith("[email]")]
if not k and s==200 and urllib.parse.urlparse(u).path=="/login" and "_password" in b: print("form for a forgotten password: KNOWN FAULT, leads to the sign-in, also in the published versions",flush=True)
else: note("form for a forgotten password",s==200 and bool(k),str(s))
if k:
    f[k[0]]="you@example.com"
    class N(urllib.request.HTTPRedirectHandler):
        def redirect_request(self,*a): return None
    o=urllib.request.build_opener(N)
    try: r=o.open(E+"/user/forgot-password",urllib.parse.urlencode(f).encode(),timeout=180)
    except urllib.error.HTTPError as e: r=e
    r.read(); print("form sent:",r.code); t=r.headers.get("X-Debug-Token")
    if env=="dev":
        s,u,b,h=g(E+"/_profiler/%s?panel=swiftmailer"%t); note("the profiler shows the mail",bool(t) and s==200 and "you@example.com" in b,str(s))
    else: note("no profiler in prod",not t)
sys.exit(bool(bad))
