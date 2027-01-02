# Shows what the pages of a new demo project really contain, so that the checks look for the right things.
import re,sys,html,urllib.parse,sqlite3
sys.argv=[sys.argv[0],"dev"]+sys.argv[1:]; src=open(".github/visit.py" if False else sys.argv[2]).read(); exec(src[:src.index("g=client()\nfor p in")])
def tags(b): return sorted({m for m in re.findall(r'name="([^"]+)"',b)})[:40]
g=client(); s,u,b,h=g(E+"/user/forgot-password"); print("FORGOT",s,u,tags(b),re.findall(r"<title>([^<]*)",b)[:1]); f=b
print("links on the sign-in page:",re.findall(r'href="([^"]*(?:forgot|password)[^"]*)"',g(E+"/login")[2])[:5])
for x in ("/user/forgot-password/login","/user/forgot-password/migration"): s,u,b,h=g(E+x); print(" ",x,s,u,tags(b)[:12])
g=client(); s,u,b,h=g(L+"/user/login"); d={k:v for k,v in fields(b).items() if k!="RegisterButton"}; print("LEGACY LOGIN fields",d.keys(),re.findall(r'<form[^>]*action="([^"]*)"',b)); d.update(Login="admin",Password="publish"); d.setdefault("LoginButton","Login")
s,u,b,h=g(L+"/user/login",d); print("after",s,u,re.findall(r"<title>([^<]*)",b)[:1],"logout links",re.findall(r'href="([^"]*logout[^"]*)"',b)[:3],"Password field",'type="password"' in b)
for p in ("/","/content/view/full/2","/content/dashboard"): s,u,b,h=g(L+p); print(" ",p,s,u,re.findall(r"<title>([^<]*)",b)[:1],re.findall(r'href="([^"]*logout[^"]*)"',b)[:2])
g=client(); todo=["/","/en/"]; seen=set(); n=0
while todo and n<90:
    p=todo.pop(0)
    if p in seen: continue
    seen.add(p); n+=1; s,u,b,h=g("http://127.0.0.1:8080"+p)
    for x in re.findall(r"<form.*?</form>",b,re.S):
        t=tags(x)
        if any("collection" in i or "_token" in i for i in t): print("FORM on",p,t[:12],re.findall(r'action="([^"]*)"',x)[:1])
    for a in re.findall(r'href="(/[^"#?]*)"',b):
        a=html.unescape(a)
        if a not in seen and not re.search(r"\.(css|js|png|jpe?g|svg|ico|pdf|xml|webp|woff2?)$|^/(_|bundles|assets|var)",a): (todo.insert(0,a) if re.search("kontakt|contact|feedback|form",a,re.I) else todo.append(a))
print("pages read",n)
