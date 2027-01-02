# Looks at the demo forms of a new project like a visitor. Prints no address that is not an example.
import re,sqlite3,subprocess,sys,urllib.error,urllib.request
B="http://127.0.0.1:8080"; my=sys.argv[1]=="mysql"
class M:
    def execute(self,q,a=()):
        for v in a: q=q.replace("?",str(int(v)),1)
        r=subprocess.run(["docker","exec","db","mariadb","-uroot","-proot","nexus","-N","-B","-e",q],capture_output=True,text=True,check=True).stdout
        L=[tuple(None if x=="NULL" else x for x in l.split("\t")) for l in r.split("\n") if l]; return type("R",(list,),{"fetchall":lambda z:list(z)})(L)
c=M() if my else sqlite3.connect(sys.argv[1]); T={x[0] for x in c.execute("show tables" if my else "select name from sqlite_master")}; n="ibexa_content_field" in T; bad=0
N=dict(f="ibexa_content_field",d="ibexa_content_type_field_definition",k="ibexa_content_type",o="ibexa_content",t="ibexa_content_tree",u="ibexa_user",ci="content_type_id",ai="content_type_field_definition_id",s="status") if n else dict(f="ezcontentobject_attribute",d="ezcontentclass_attribute",k="ezcontentclass",o="ezcontentobject",t="ezcontentobject_tree",u="ezuser",ci="contentclass_id",ai="contentclassattribute_id",s="version")
ex=lambda a: a if a.endswith("@example.com") else "NOT AN EXAMPLE"
def get(p,hops=6):
    # Python before 3.11 does not follow a 308 by itself
    try: r=urllib.request.urlopen(B+p,timeout=180)
    except urllib.error.HTTPError as e:
        r=e; l=e.headers.get("Location")
        if e.code==308 and l and hops: return get(l[len(B):] if l.startswith(B) else l if l.startswith("/") else "/?elsewhere",hops-1)
    return r.status if hasattr(r,"status") else r.code,r.geturl()[len(B):],r.read().decode("utf8","replace")
s,u,b=get("/"); print("front page",s,"layout blocks",b.count("ngl-")); bad|=s!=200
acc=[x[0] for x in c.execute(f"select email from {N['u']}")]; print("accounts:",", ".join(map(ex,acc))); bad|=any(not x.endswith("@example.com") for x in acc)
q=c.execute("select distinct k.identifier,o.id,t.main_node_id from {k} k join {d} a on a.{ci}=k.id and a.is_information_collector=1 join {o} o on o.{ci}=k.id and o.status=1 join {t} t on t.contentobject_id=o.id and t.node_id=t.main_node_id where k.{s}=0".format(**N)).fetchall(); shown=0
for kind,i,node in q:
    r=c.execute("select a.identifier,f.version,f.language_code,f.data_text,f.sort_key_string from {f} f join {d} a on a.id=f.{ai} and a.{s}=0 where f.contentobject_id=? and a.identifier in('recipient','sender','cc','bcc')".format(**N),(i,)).fetchall()
    v={ex(x) for l in r for x in l[3:] if x and "@" in x}; rec=[l for l in r if l[0]=="recipient"]; print(kind,i,"recipient fields",len(rec),"values",", ".join(sorted(v)) or "none"); bad|= "NOT AN EXAMPLE" in v or (bool(rec) and v!={"you@example.com"})
    for p in(f"/view/content/{i}/full/1/{node}",f"/content/location/{node}"):
        s,u,b=get(p); A=re.findall(r"<form.*?</form>",b,re.S); F=[f for f in A if "js-form-embed" in f or "info_collection" in f or re.search(r"name=\"[^\"]*sender",f)]; print("   ",p,s,"at",u,"title",(re.findall(r"<title>([^<]*)",b) or ["-"])[0].strip()[:60],"forms",len(F),"of",len(A),"form tags, form-wrapper",b.count("form-wrapper"),"layout blocks",b.count("ngl-"),"fields",sum(len(re.findall(r"<(?:input|textarea|select)\b",f)) for f in F))
        if s==200 and F: shown+=1; break
print("forms shown:",shown,"of",len(q)); bad|= not q or shown==0; sys.exit(bool(bad))
