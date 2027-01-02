# the first places of an error page in dev
import re,sys,html
s=open(sys.argv[1],errors='replace').read(); s=re.sub(r'(?s)<(script|style|svg)\b.*?</\1>',' ',s)
t=lambda x:' '.join(html.unescape(re.sub(r'<[^>]+>',' ',x)).split())
m=re.search(r'(?s)<h1[^>]*exception-message[^>]*>(.*?)</h1>',s) or re.search(r'(?s)<title>(.*?)</title>',s)
print('message:',t(m.group(1))[:300] if m else '-')
for x in re.findall(r'(?s)<div class="trace-line-header[^"]*"[^>]*>(.*?)</div>',s)[:16]: print('  ',t(x)[:260])
