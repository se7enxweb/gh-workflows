# kern5set.py FILE NAME=VALUE...: writes the lines a project adds for the mails of the kernel
import re,sys,yaml
f=sys.argv[1]; s=open(f).read(); kv=[a.split("=",1) for a in sys.argv[2:]]
if "app.legacy.injected_settings:" in s:
    new="".join(f"        'site.ini/MailSettings/{k}': '{v}'\n" for k,v in kv); s=s.replace("    app.legacy.injected_settings:\n","    app.legacy.injected_settings:\n"+new,1)
else:
    ind=re.search(r"(?m)^( *)MailSettings/AdminEmail:",s)[1]; s=re.sub(r"(?m)^ *(# *)?MailSettings/.*\n?","",s); s=s.rstrip("\n")+"\n"
    i=s.index("                site.ini:\n",s.index("            injected_settings:\n",s.index("        default:\n")))+len("                site.ini:\n"); s=s[:i]+"".join(f'{ind}MailSettings/{k}: "{v}"\n' for k,v in kv)+s[i:]
yaml.safe_load(s); open(f,"w").write(s)
