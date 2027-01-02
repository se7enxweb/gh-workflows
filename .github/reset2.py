# Follows two faults: the kernel's administration after the sign-in, and the form for a forgotten password.
import sys,re,hashlib,http.cookiejar,urllib.request,urllib.parse,urllib.error,html
import os; E=os.environ.get("ADMIN","http://edit.platform.cjw.demo.se7enx.com:8080"); O="/".join(E.split("/")[:3]); L="http://legacy.platform.cjw.demo.se7enx.com:8080"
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
import quopri,time
def login(pw):
    j,g=client(); s,b,h=g(E+"/login"); f={k:v for k,v in fields(b).items() if k.startswith("_")}; f.update(_username="admin",_password=pw); s,b,h=g(E+"/login_check",f); w=urllib.parse.urlparse(h.get("Location") or "").path; s,b,h=g(E+"/dashboard"); print("LOOK sign-in leads to",w,"then /dashboard",s,"logout" in b); return (bool(w) and not w.endswith("/login")) if E.endswith("/ngadminui") else s==200 and "logout" in b and "_password" not in b
def note(n,ok,x=""):
    print("LOOK",n,"ok" if ok else "FAILED",x,flush=True)
    if not ok: bad.append(n)
bad=[]; M=sys.argv[2]; new="Another-pass-7x"
if sys.argv[1]=="ask":
    note("sign-in with the first password",login("publish")); j,g=client(); s,b,h=g(E+"/user/forgot-password"); f=fields(b); k=[x for x in f if x.endswith("[email]")]; note("form opens",bool(k),s); f[k[0]]="you@example.com"; s,b,h=g(E+"/user/forgot-password",f); note("form sent",s==200,s)
else:
    t=quopri.decodestring(open(M,"rb").read()).decode("utf8","replace"); u=re.findall(r"https?://[^\s\"'<>]+/user/reset-password/[A-Za-z0-9]+",t); note("link in the mail",bool(u),len(u)); p=urllib.parse.urlparse(u[0]); print("LOOK the link leads to the administration:",u[0].startswith(E))
    j,g=client(); s,b,h=g(O+p.path); f=fields(b); k=[x for x in f if "new_password" in x]; note("link opens the form",len(k)==2,"%s to %s"%(s,h.get("Location")))
    for x in k: f[x]=new
    s,b,h=g(O+p.path,f); note("new password sent",s==200,s); note("sign-in with the new password",login(new)); note("the first password no longer works",not login("publish")); s,b,h=client()[1](O+p.path); note("the link works only once","new_password" not in b,s)
sys.exit(bool(bad))
