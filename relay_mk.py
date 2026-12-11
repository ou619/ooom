import socket, threading, sys, time
L_PORT = 18850
T_HOST = "100.127.196.55"
T_PORT = 18840
def pipe(a, b):
    try:
        while True:
            d = a.recv(65536)
            if not d:
                break
            b.sendall(d)
    except Exception:
        pass
    finally:
        for x in (a, b):
            try:
                x.close()
            except Exception:
                pass
def handle(c):
    try:
        s = socket.create_connection((T_HOST, T_PORT), 10)
    except Exception as ex:
        open(r"C:\Users\ouzhi\_fw\relay.log", "a").write("upfail %s\n" % ex)
        try:
            c.close()
        except Exception:
            pass
        return
    threading.Thread(target=pipe, args=(c, s), daemon=True).start()
    threading.Thread(target=pipe, args=(s, c), daemon=True).start()
srv = socket.socket()
srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(("0.0.0.0", L_PORT))
srv.listen(64)
open(r"C:\Users\ouzhi\_fw\relay.log", "w").write("up %s:%d -> %s:%d %s\n" % ("0.0.0.0", L_PORT, T_HOST, T_PORT, time.strftime("%H:%M:%S")))
while True:
    c, _ = srv.accept()
    threading.Thread(target=handle, args=(c,), daemon=True).start()
