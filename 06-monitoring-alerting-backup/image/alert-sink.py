"""Minimal Alertmanager webhook receiver: prints every notification as one JSON line.

Stands in for e-mail, Slack or Teams in the lab, so that the tests can prove that an
alert was not only firing but also delivered.
"""
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        try:
            payload = json.loads(body)
            for alert in payload.get("alerts", []):
                print(json.dumps({
                    "status": alert.get("status"),
                    "alertname": alert.get("labels", {}).get("alertname"),
                    "severity": alert.get("labels", {}).get("severity"),
                    "summary": alert.get("annotations", {}).get("summary"),
                }), flush=True)
            self.send_response(200)
        except (ValueError, AttributeError):
            self.send_response(400)
        self.end_headers()

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    print("alert-sink listening on :9099", file=sys.stderr, flush=True)
    HTTPServer(("0.0.0.0", 9099), Handler).serve_forever()
