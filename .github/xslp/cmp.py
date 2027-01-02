import json,sys,difflib
a,b=[json.load(open(f)) for f in sys.argv[1:3]]; n=0
for k in sorted(set(a)|set(b)):
    x,y=a.get(k,''),b.get(k,'')
    if x==y: continue
    n+=1; print('DIFFERENT',k)
    for l in list(difflib.unified_diff(x.splitlines(),y.splitlines(),'before','after',lineterm='',n=0))[2:14]: print('   ',l[:300])
print(len(a),'texts,',n,'different,',sum(v.startswith('ERROR') for v in a.values()),'errors before,',sum(v.startswith('ERROR') for v in b.values()),'errors after,',sum(v.startswith('cannot') for v in a.values()),'not readable as XML')
