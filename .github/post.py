# Sends every form of the two demo pages like a visitor. Prints statuses only.
import hashlib,html,http.cookiejar,re,sys,urllib.error,urllib.parse,urllib.request
B="http://127.0.0.1:8080"; at=lambda t,a: html.unescape(m.group(1)) if (m:=re.search(r'\b%s="([^"]*)"'%a,t)) else ""; bad=0
for p in("/kontaktformular","/showcase/form-test"):
    o=urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
    def go(u,d=None,ajax=False):
        r=urllib.request.Request(u,urllib.parse.urlencode(d).encode() if d else None,{"X-Requested-With":"XMLHttpRequest","Referer":B+"/"} if ajax else {})
        try: r=o.open(r,timeout=180)
        except urllib.error.HTTPError as e: r=e
        return r.code,r.geturl(),r.read().decode("utf8","replace")
    s,u,b=go(B+p); F=[f for f in re.findall(r"<form.*?</form>",b,re.S) if "information_collection" in f or "_token" in f]
    if not F: print("LOOK page",p,s,"no form"); bad=1
    for f in F[:1]:
        d={}
        for t in re.findall(r"<(?:input|textarea|select|button)\b[^>]*>",f):
            n=at(t,"name"); y=at(t,"type")
            if not n or y=="file": continue
            if y in("hidden","submit") or t.startswith("<button"): d[n]=at(t,"value")
            elif y in("checkbox","radio"): d.setdefault(n,at(t,"value") or "1")
            elif y=="email" or "mail" in n.lower(): d[n]="visitor@example.com"
            elif t.startswith("<select"): v=re.findall(r'<option[^>]*value="([^"]+)"',f[f.index(t):].split("</select>")[0]); d[n]=v[0] if v else ""
            else: d[n]="12345" if re.search("phone|number|tel",n,re.I) else "Trial"
        a=at(re.match(r"<form[^>]*>",f).group(0),"action"); s2,_,b2=go(urllib.parse.urljoin(u,a) if a else u,d,"ajax" in a); print("LOOK form on",p,"sent, answer",s2,"text",hashlib.sha1(re.sub(r"<[^>]*>|[0-9a-f]{8,}|\d+|\s+"," ",re.sub(r"(?s)<script.*?</script>|\"_?token.*?,","",b2)).encode()).hexdigest()[:8],"length",len(b2))
sys.exit(bad)
