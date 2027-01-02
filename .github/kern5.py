# Asks the kernel for a new password like a visitor. Prints no address and no link.
import html,http.cookiejar,re,sys,urllib.error,urllib.parse,urllib.request
B=sys.argv[1]
o=urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
def go(u,d=None):
    try: r=o.open(u,urllib.parse.urlencode(d).encode() if d else None,timeout=180)
    except urllib.error.HTTPError as e: r=e
    return r.code,r.geturl(),r.read().decode("utf8","replace")
s,u,b=go(B+"/user/forgotpassword"); F=[f for f in re.findall(r"<form.*?</form>",b,re.S) if "UserEmail" in f]
print("kernel form for a forgotten password:",s,urllib.parse.urlparse(u).path,"forms",len(F))
if not F: sys.exit(1)
d={}
for t in re.findall(r"<(?:input|button)\b[^>]*>",F[0]):
    n=re.search(r'name="([^"]+)"',t); v=re.search(r'value="([^"]*)"',t)
    if n: d[html.unescape(n[1])]=html.unescape(v[1]) if v else ""
d["UserEmail"]="you@example.com"; d={k:v for k,v in d.items() if k not in("CancelButton","Cancel")}
a=re.search(r'action="([^"]*)"',F[0]); s,u,b=go(urllib.parse.urljoin(u,html.unescape(a[1])) if a else u,d)
print("kernel form sent:",s,"fields",",".join(sorted(d)))
print("answer names a sent mail:",bool(re.search("mail",b,re.I)))
