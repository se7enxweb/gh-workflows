# rest.py CONTENT FIELD LANGUAGE TEXT: signs in over REST, makes a draft, changes one field, publishes it (every request through Varnish)
import json,subprocess,sys
B="http://www.example.com/api/ezp/v2"; J="/tmp/jar"; cid,field,lang,text=sys.argv[1:5]; token=""
def call(m,path,body=None,typ=None,acc="application/json",real=None):
    a=["curl","-s","-m","200","--connect-to","www.example.com:80:127.0.0.1:6081","-b",J,"-c",J,"-w","\n%{http_code}","-X",m if not real else "POST","-H","Accept: "+acc]
    if real: a+=["-H","X-HTTP-Method-Override: "+real]
    if token: a+=["-H","X-CSRF-Token: "+token]
    if body is not None: a+=["-H","Content-Type: "+typ,"-d",json.dumps(body)]
    else: a+=["-H","Content-Length: 0"] if m!="GET" else []
    o=subprocess.run(a+[path if path.startswith("http") else B+path],capture_output=True,text=True).stdout; b,_,c=o.rpartition("\n")
    print("   REST",real or m,path.replace(B,""),c); 
    if c[:1] not in "23": print(b[:900]); sys.exit(1)
    return json.loads(b) if b.strip().startswith("{") else {}
s=call("POST","/user/sessions",{"SessionInput":{"login":"admin","password":"publish"}},"application/vnd.ez.api.SessionInput+json","application/vnd.ez.api.Session+json"); token=s["Session"]["csrfToken"]
v=call("POST",f"/content/objects/{cid}/currentversion",acc="application/vnd.ez.api.Version+json",real="COPY"); n=v["Version"]["VersionInfo"]["versionNo"]
call("POST",f"/content/objects/{cid}/versions/{n}",{"VersionUpdate":{"modificationDate":"2027-01-02T12:00:00","initialLanguageCode":lang,"fields":{"field":[{"fieldDefinitionIdentifier":field,"languageCode":lang,"fieldValue":text}]}}},"application/vnd.ez.api.VersionUpdate+json","application/vnd.ez.api.Version+json",real="PATCH")
call("POST",f"/content/objects/{cid}/versions/{n}",real="PUBLISH")
print("   published version",n)
