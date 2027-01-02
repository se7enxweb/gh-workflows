# What the change adds to the routes and services, and whether every route named in the templates exists.
import json,os,re,sys
h=sys.argv[1]; L=lambda f:json.load(open(f"{h}/{f}.json")); a,b=L("r-before"),L("r-after"); bad=0
print("routes:",len(a),"before,",len(b),"after; new:",", ".join(sorted(set(b)-set(a)))); ch=[k for k in a if a[k]!=b.get(k)]; print("routes changed or gone:",ch or "none"); bad|=bool(ch)
def D(x): return {**x.get("definitions",{}),**{k:v for k,v in x.get("aliases",{}).items()}}
a,b=D(L("c-before")),D(L("c-after")); print("services new:",", ".join(sorted(set(b)-set(a)))); ch=[k for k in a if k not in b or a[k]!=b[k]]; print("services changed or gone:",ch[:8] or "none",len(ch))
R=L("r-after"); used={}
for d,_,fs in os.walk(sys.argv[2]):
    for f in fs:
        if f.endswith(".twig"):
            for n in re.findall(r"(?:path|url)\(\s*'([\w.]+)'",open(f"{d}/{f}",encoding="utf8").read()): used.setdefault(n,set()).add(f"{d}/{f}")
miss={n:sorted(f)[:3] for n,f in used.items() if n not in R}; print("routes named in the templates:",len(used),"missing:",miss or "none")
S=L("c-after"); ids=set(D(S)); need=set()
for d,_,fs in os.walk(sys.argv[3]):
    for f in fs:
        if f.endswith(("yaml","yml")): need|=set(re.findall(r"(ngsite\.controller\.[\w.]+)",open(f"{d}/{f}",encoding="utf8").read()))
m=sorted(n for n in need if n not in ids); print("controllers named in the settings:",len(need),"missing:",m or "none"); sys.exit(bool(bad or m or [x for x in miss if x.startswith("ngsite_")]))
