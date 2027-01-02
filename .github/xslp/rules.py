# All layout rules off (pages without a layout) or on again.
import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute("update nglayouts_rule_data set enabled=?",(int(sys.argv[2]),)); c.commit(); print(c.execute("select count(*) from nglayouts_rule_data where enabled=1").fetchone()[0])
