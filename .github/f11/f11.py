# Uses the forms like a visitor. Prints no address that is not an example.
import html,http.cookiejar,re,sqlite3,subprocess,sys,time,urllib.error,urllib.parse,urllib.request
mode,DB,RC=sys.argv[1:4]; B="http://127.0.0.1:8080"; bad=0
def q(s,*a):
    c=sqlite3.connect(DB,timeout=30); r=c.execute(s,a).fetchall(); c.commit(); c.close(); return r
def ck(ok,*a):
    global bad; bad|=not ok; print("ok  " if ok else "FAILED",*a)
class V:
    def __init__(s): s.o=urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
    def go(s,u,d=None,m=None,h={}):
        r=urllib.request.Request(urllib.parse.urljoin(B,u),urllib.parse.urlencode(d).encode() if d is not None else None,h,method=m)
        try: r=s.o.open(r,timeout=240)
        except urllib.error.HTTPError as e: r=e
        return r.code,r.read().decode("utf8","replace"),r.headers
at=lambda t,a: html.unescape(m.group(1)) if (m:=re.search(r'\b%s="([^"]*)"'%a,t)) else ""
def forms(b): return [f for f in re.findall(r"<form.*?</form>",b,re.S) if "information_collection" in f]
def fill(f):
    d={}
    for t in re.findall(r"<(?:input|textarea|select|button)\b[^>]*>",f):
        n=at(t,"name"); y=at(t,"type")
        if not n or y=="file": continue
        if y in("hidden","submit") or t.startswith("<button"): d[n]=at(t,"value")
        elif y in("checkbox","radio"): d.setdefault(n,at(t,"value") or "1")
        elif "middle_name" in n: d[n]=""
        elif y=="email" or "mail" in n.lower(): d[n]="visitor@example.com"
        elif t.startswith("<select"): v=re.findall(r'<option[^>]*value="([^"]+)"',f[f.index(t):].split("</select>")[0]); d[n]=v[0] if v else ""
        else: d[n]="12345" if re.search("phone|number|tel",n,re.I) else "Trial"
    return d
entries=lambda: q("select count(*) from ezinfocollection")[0][0]
rc=lambda: open(RC).read().split()
def ids(t): return [x[0] for x in q("select o.id from ezcontentobject o join ezcontentclass c on c.id=o.contentclass_id and c.version=0 where c.identifier=? and o.status=1 order by o.id",t)]
H={"X-Requested-With":"XMLHttpRequest"}
def send(v,p,want_entry,want_mail,text,change=None):
    s,b,_=v.go(p); F=forms(b); ck(s==200 and len(F)>=1,p,"opens",s,"forms",len(F))
    if not F: return
    f=F[0]; d=fill(f); a=at(re.match(r"<form[^>]*>",f).group(0),"action"); 
    if change: change(d)
    e,r=entries(),len(rc()); s,b,h=v.go(a or p,d,h=H); time.sleep(1); new=rc()[r:]
    ck(s==200 and entries()-e==want_entry and new==want_mail,text,p,"to",re.sub(r"\d+","N",a) or "the page","answer",s,"entries +%d"%(entries()-e),"mail to",new or "nobody","form again" if forms(b) else "thank-you text","cache",h.get("Cache-Control"))
    return b
v=V(); P=("/contact","/showcase/form-test"); con,job,lead=ids("ng_contact_form"),ids("ng_job_application_form"),ids("ng_lead_form")
if mode=="forms":
    for p in P: send(v,p,1,["you@example.com"],"sent from")
    def empty(d):
        for k in d:
            if "sender_email" in k: d[k]=""
    b=send(v,P[0],0,[],"without the visitor's address",empty); ck(bool(b and forms(b)),"the form comes back with the error")
    def honey(d):
        k=[k for k in d if "middle_name" in k]; print("honeypot field in the form:",k or "none")
        for x in k: d[x]="filled"
    b=send(v,P[0],0,[],"with the hidden field filled in",honey); ck(bool(b and not forms(b)),"its sender sees the thank-you text")
    for n,L in("contact",con[:1]),("job application",job),("enquiry",lead):
        for i in L: 
            s,b,h=v.go(f"/info-collection/view-modal/{i}/2"); F=forms(b); ck(s==200 and len(F)==1 and "modal" in b,"pop-up",n,s,"forms",len(F),"cache",h.get("Cache-Control"))
            if n=="enquiry" and F:
                d=fill(F[0]); e,r=entries(),len(rc()); s,b,_=v.go(at(re.match(r"<form[^>]*>",F[0]).group(0),"action"),d,h=H); time.sleep(1); ck(s==200 and entries()-e==1 and rc()[r:]==["you@example.com"],"pop-up",n,"sent",s,"entries +%d"%(entries()-e),"mail to",rc()[r:] or "nobody")
    w=q("select value from (select data_text value from ezinfocollection_attribute) where value like 'http%'"); print("stored addresses of the page:",sorted({x[0] for x in w})[:4])
if mode=="refuse":
    page=ids("ng_landing_page")[:1] or ids("ng_article")[:1]; L=lead[0]; d=fill(forms(v.go(f"/info-collection/view-modal/{L}")[1])[0])
    def no(text,u,want,data=None,m=None):
        e,r=entries(),len(rc()); s,b,_=v.go(u,data,m,H); time.sleep(.5); ck(s==want and entries()==e and len(rc())==r and not forms(b),text,re.sub(r"/\d+","/N",u),"answer",s)
    no("unknown id","/info-collection/view-modal/999999",404); no("unknown id","/info-collection/ajax-submit/999999",404,d); no("unknown id","/view-modal/999999",404); no("letters as id","/info-collection/view-modal/abc",404)
    no("content that is no form",f"/info-collection/view-modal/{page[0]}",404); no("content that is no form",f"/info-collection/ajax-submit/{page[0]}",404,d); no("form address opened without sending",f"/info-collection/ajax-submit/{L}",405)
    clr=lambda: (subprocess.run("php bin/console cache:clear && php bin/console cache:pool:clear cache.app",shell=True,capture_output=True))
    o=q("select section_id from ezcontentobject where id=?",L)[0][0]; rows=q("select id,name from ezsection"); users=[i for i,n in rows if "user" in n.lower()][:1] or [2]
    q("update ezcontentobject set section_id=? where id=?",users[0],L); clr()
    s0=v.go(f"/view/content/{L}/full/1")[0]; print("page of the form in the section of the accounts:",s0)
    no("form the visitor may not read",f"/info-collection/view-modal/{L}",404); no("form the visitor may not read",f"/info-collection/ajax-submit/{L}",404,d); no("form the visitor may not read",f"/view-modal/{L}",404)
    q("update ezcontentobject set section_id=? where id=?",o,L); q("update ezcontentobject_tree set is_invisible=1,is_hidden=1 where contentobject_id=?",L); clr()
    no("hidden form",f"/info-collection/view-modal/{L}",404); no("hidden form",f"/info-collection/ajax-submit/{L}",404,d)
    q("update ezcontentobject_tree set is_invisible=0,is_hidden=0 where contentobject_id=?",L); clr(); s,b,_=v.go(f"/info-collection/view-modal/{L}"); ck(s==200 and forms(b),"the same form, visible again",s)
    s,b,_=v.go(f"/info-collection/view-modal/{L}/999999"); ck(s==200,"pop-up with an unknown page",s)
if mode=="setting":
    for p in P: send(v,p,1,["setting@example.com"],"no recipient in the form, from")
if mode.startswith("none"):
    for p in P: send(v,p,1,[],"no recipient anywhere, from")
sys.exit(bool(bad))
