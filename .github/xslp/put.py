# Two articles of the demo get an XML text: a complete one and one that is no valid XML.
import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); q=lambda s,*a:c.execute(s,a).fetchall()
print('XML text fields of the demo before:',q("select count(*) from ezcontentclass_attribute where data_type_string='ezxmltext'")[0][0],file=sys.stderr)
print('types with rich text:',sorted({r[0] for r in q("select c.identifier from ezcontentclass_attribute a join ezcontentclass c on c.id=a.contentclass_id where a.data_type_string='ezrichtext'")}),file=sys.stderr)
a,cl=q("select a.id,c.id from ezcontentclass_attribute a join ezcontentclass c on c.id=a.contentclass_id and c.version=a.version where c.identifier='ng_article' and a.identifier='body' and a.version=0")[0]
o=q("select o.id,t.node_id from ezcontentobject o join ezcontentobject_tree t on t.contentobject_id=o.id and t.node_id=t.main_node_id where o.contentclass_id=? and o.status=1 and t.is_invisible=0 order by o.id limit 2",cl)
print('ng_article body:',q("select data_type_string from ezcontentclass_attribute where id=?",a),'pages:',o,file=sys.stderr)
mode=sys.argv[2] if len(sys.argv)>2 else ''
if mode=='only-the-addresses':
    for n,(i,t) in zip(('first','second'),o): print(n,'/view/content/%d/full/1/%d'%(i,t))
    sys.exit()
if mode=='visitor-addresses': # the addresses a visitor uses: from the whole path down to the last part, because a site can start below the root
    from urllib.parse import quote
    for i,t in q("select o.id,t.node_id from ezcontentobject o join ezcontentobject_tree t on t.contentobject_id=o.id and t.node_id=t.main_node_id where o.contentclass_id=? and o.status=1 and t.is_invisible=0 order by o.id limit 40",cl):
        for p,x in q("select parent,text from ezurlalias_ml where action=? and is_original=1 and is_alias=0","eznode:%d"%t):
            w=[x]
            while p and len(w)<12:
                r=q("select parent,text from ezurlalias_ml where id=? and is_original=1 order by is_alias limit 1",p)
                if not r: break
                p,x=r[0]; w.insert(0,x)
            w=[x for x in w if x]
            for k in range(len(w)): print(i,t,'/'+'/'.join(quote(x) for x in w[k:]))
    sys.exit()
chosen=None
if mode: # a file with "object node path", the two pages to use
    chosen=[l.split() for l in open(mode)]; o=[(int(a),int(b)) for a,b,_ in chosen]
head='<?xml version="1.0" encoding="utf-8"?>\n<section xmlns:image="http://ez.no/namespaces/ezpublish3/image/" xmlns:xhtml="http://ez.no/namespaces/ezpublish3/xhtml/" xmlns:custom="http://ez.no/namespaces/ezpublish3/custom/">'
good=head+'<section><header>Trialheading</header><paragraph>Trialtext <strong>bold</strong> <emphasize>word</emphasize></paragraph><paragraph><ul><li><paragraph>Triallist</paragraph></li></ul></paragraph><paragraph><table class="default" border="1" width="100%"><tr><td><paragraph>Trialcell</paragraph></td></tr></table></paragraph></section></section>'
broken=head+'<section><paragraph>Trialbroken <strong>bold</paragraph></section>'
c.execute("update ezcontentclass_attribute set data_type_string='ezxmltext' where id=?",(a,))
c.execute("update ezcontentobject_attribute set data_type_string='ezxmltext',data_text=? where contentclassattribute_id=?",(good,a))
c.execute("update ezcontentobject_attribute set data_text=? where contentclassattribute_id=? and contentobject_id=?",(broken,a,o[1][0])); c.commit()
for k,(n,(i,t)) in enumerate(zip(('good','broken'),o)): print(n,chosen[k][2] if chosen else '/view/content/%d/full/1/%d'%(i,t))
