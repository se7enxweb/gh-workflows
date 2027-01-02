# The mails one after the other: addresses in the text, without printing any that is not an example.
import email,os,re,sys
from email import policy
if not os.path.exists(sys.argv[1]): print("no mail"); sys.exit(0)
t=open(sys.argv[1],"rb").read(); bad=0
for m in [email.message_from_bytes(x,policy=policy.default) for x in re.split(rb"(?m)^(?=Message-ID:)",t) if b"Subject:" in x]:
    b="".join(p.get_content() for p in m.walk() if p.get_content_type().startswith("text/")); a=re.findall(r"[\w.+-]+@[\w-]+\.[\w.-]+",b); o=[x for x in a if not re.search(r"@example\.(com|org)$",x)]; bad+=len(o)
    i=b.find('id="impressum"'); f=b[i:b.find("</p>",i)] if i>0 else ""
    print("mail text",len(b),"characters, other than example addresses",len(o),"| footer with the sender of the settings:","sender@example.com" in f,"| site name in the footer:",bool(re.sub(r"<[^>]*>|\s","",f.split("<br",1)[0].split(">",1)[-1])))
sys.exit(1 if bad else 0)
