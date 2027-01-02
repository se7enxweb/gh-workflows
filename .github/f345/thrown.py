# only here: every exception is written to a file as well
import re,sys
p,o=sys.argv[1:]; s=open(p).read(); i=s.index("function handle("); m=re.compile(r"\} catch \(\\(Throwable|Exception) \$e\) \{\n").search(s,i)
new=r"""} catch (\Throwable $e) {
            for ($x = $e; $x; $x = $x->getPrevious()) { @file_put_contents('@@O', get_class($x).': '.$x->getMessage().' at '.basename($x->getFile()).':'.$x->getLine().' '.preg_replace('/\s+/', ' ', substr(preg_replace('/\(.*?\)/', '()', $x->getTraceAsString()), 0, 700))."\n", FILE_APPEND); }
            if (!$e instanceof \@@C) { throw $e; }
""".replace("@@O",o).replace("@@C",m[1])
open(p,"w").write(s[:m.start()]+new+s[m.end():])
