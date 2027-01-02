# Follows two faults: the kernel's administration after the sign-in, and the form for a forgotten password.
import sys,re,hashlib,http.cookiejar,urllib.request,urllib.parse,urllib.error,html
E="http://edit.platform.cjw.demo.se7enx.com:8080"; L="http://legacy.platform.cjw.demo.se7enx.com:8080"
class N(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*a): return None
def client():
    j=http.cookiejar.CookieJar(); o=urllib.request.build_opener(urllib.request.HTTPCookieProcessor(j),N)
    def go(u,d=None):
        try: r=o.open(u,urllib.parse.urlencode(d).encode() if d else None,timeout=180)
        except urllib.error.HTTPError as e: r=e
        return r.code,r.read().decode("utf8","replace"),r.headers
    return j,go
def fields(b): return {html.unescape(m[1]):html.unescape(v[1] if (v:=re.search(r'value="([^"]*)"',t)) else "") for t in re.findall(r"<(?:input|button)[^>]*>",b) if (m:=re.search(r'name="([^"]+)"',t))}
def jar(j): return " ".join(sorted("%s=%s"%(c.name[:14],hashlib.sha1(c.value.encode()).hexdigest()[:5]) for c in j))
if sys.argv[1]=="legacy":
    j,g=client(); s,b,h=g(L+"/user/login"); f={k:v for k,v in fields(b).items() if k!="RegisterButton"}; f.update(Login="admin",Password="publish"); f.setdefault("LoginButton","Login"); print("LOOK form",s,jar(j))
    s,b,h=g(L+"/user/login",f); print("LOOK sign-in",s,"to",h.get("Location"),"| sets",[re.split("[=;]",c)[0] for c in h.get_all("Set-Cookie") or []],jar(j))
    for p in ("/","/","/","/content/view/full/2","/content/view/full/2","/content/dashboard","/content/dashboard","/content/view/full/43","/content/view/full/43","/user/preferences/get/x","/setup/cache","/setup/cache","/?x=1","/?x=2"):
        s,b,h=g(L+p); print("LOOK",p,s,"signed in" if "user/logout" in b else "SIGN-IN FORM" if 'type="password"' in b else "other","| to",h.get("Location"),"| sets",len(h.get_all("Set-Cookie") or []),jar(j),"|",{k:h.get(k) for k in ("Cache-Control","Age","X-Symfony-Cache","X-Content-Digest","ETag","X-User-Hash","Vary") if h.get(k)})
elif sys.argv[1]=="anon":
    for p in ("/","/","/content/view/full/2","/content/view/full/2"):
        j,g=client(); s,b,h=g(L+p); print("LOOK visitor without sign-in",p,s,"SIGN-IN FORM" if 'type="password"' in b else "other",{k:h.get(k) for k in ("Cache-Control","Age","X-Symfony-Cache") if h.get(k)})
else:
    j,g=client(); s,b,h=g(E+"/user/forgot-password"); f=fields(b); k=[x for x in f if x.endswith("[email]")]; print("LOOK forgot",s,"to",h.get("Location"),"field for the address:",bool(k))
    for p in ("/","/content/dashboard","/user/settings/list","/xuser/reset-password/a/b"): s,b,h=client()[1](E+p); print("LOOK still closed",p,s,h.get("Location"))
    if k:
        f[k[0]]="you@example.com"; s,b,h=g(E+"/user/forgot-password",f); print("LOOK form sent",s,"to",h.get("Location"))
        if len(sys.argv)>2: open(sys.argv[2],"w").write("sent")
