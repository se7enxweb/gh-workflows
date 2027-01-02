import socketserver
class H(socketserver.StreamRequestHandler):
    def handle(self):
        w=lambda x:self.wfile.write(x.encode()+b"\r\n"); w("220 sink"); data=False
        for l in self.rfile:
            l=l.strip().upper()
            if data:
                if l==b".": data=False; print("MAIL",flush=True); w("250 ok")
                continue
            if l==b"DATA": data=True; w("354 go")
            elif l==b"QUIT": w("221 bye"); return
            else: w("250 ok")
socketserver.ThreadingTCPServer.allow_reuse_address=True
socketserver.ThreadingTCPServer(("127.0.0.1",25),H).serve_forever()
