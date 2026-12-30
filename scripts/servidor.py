import json
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

out = sys.argv[1]


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        times = [position["time"] for position in body["positions"]]
        with open(out, "a") as log:
            log.write(json.dumps({"recebido": round(time.time()), "times": times}) + "\n")
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"{}")

    def log_message(self, *args):
        return


HTTPServer(("0.0.0.0", 8099), Handler).serve_forever()
