"""A web server for the tests of the webhook hook, on 127.0.0.1 only.

usage: server.py FOLDER ANSWER...

Writes its port to FOLDER/port, and each request to FOLDER/<n>.head and
FOLDER/<n>.body. It gives one ANSWER after the other and repeats the last: a status
code, "drop" (closes without an answer), "hang" (never answers), "late" (200 after two
seconds) or "slow" (200, reading the request at about 1.5 MB a second).
"""

import http.server
import itertools
import os
import pathlib
import sys
import time

folder = pathlib.Path(sys.argv[1])
answers = sys.argv[2:]
numbers = itertools.count(1)


class Handler(http.server.BaseHTTPRequestHandler):
    def answer(self):
        number = next(numbers)
        answer = answers[min(number, len(answers)) - 1]
        left = int(self.headers.get("Content-Length", 0))
        body = b""
        while left:
            part = self.rfile.read(min(left, 300_000))
            if not part:
                break
            body += part
            left -= len(part)
            if answer == "slow":
                time.sleep(0.2)
        (folder / f"{number}.body").write_bytes(body)
        (folder / f"{number}.head").write_text(f"{self.requestline}\n{self.headers}")
        if answer == "late":
            time.sleep(2)
        if answer in ("late", "slow"):
            answer = "200"
        if answer == "drop":
            self.close_connection = True
            return
        if answer == "hang":
            time.sleep(60)
            return
        self.send_response(int(answer))
        if answer.startswith("3"):
            self.send_header("Location", "/elsewhere")
        self.send_header("Content-Length", "15")
        self.end_headers()
        self.wfile.write(b"CANARY-RESPONSE")

    do_GET = do_POST = do_CONNECT = answer

    def log_message(self, *args):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
partial = folder / "port.partial"
partial.write_text(str(server.server_address[1]))
os.rename(partial, folder / "port")
server.serve_forever()
