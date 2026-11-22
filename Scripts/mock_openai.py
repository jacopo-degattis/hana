#!/usr/bin/env python3
"""Un endpoint compatibile OpenAI, in miniatura, per provare Hana senza chiavi.

Risponde a GET /v1/models e a POST /v1/chat/completions in streaming SSE.
Non fa nulla di intelligente: restituisce una risposta fissa, a pezzetti, con un
po' di ritardo per simulare un modello vero.

    python3 mock_openai.py [porta]
"""

import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ANSWER = """Ecco tre cose da ricordare per domani:

1. **La riunione delle 9:30** è stata spostata in sala grande.
2. Serve la risposta di Marco sul preventivo prima di mezzogiorno.
3. Il rilascio slitta a venerdì: il codice va congelato giovedì sera.

```swift
let promemoria = ["riunione", "preventivo", "rilascio"]
```
"""

MODELS = [
    "modello-di-prova",
    "un-altro-modello",
    "openai/gpt-4o-mini",
    "anthropic/claude-3.5-sonnet",
]


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("mock: " + (fmt % args) + "\n")

    def _json(self, payload, status=200):
        body = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _route(self):
        """Restituisce ('models'|'chat'|'unauthorized'|None) per questo percorso.

        La corrispondenza e' stretta di proposito: un server permissivo
        nasconderebbe proprio gli errori che la sonda deve far emergere.
        """
        path = self.path.split("?")[0].rstrip("/")
        if path.startswith("/errore401"):
            return "unauthorized"
        if path in ("/v1/models", "/models"):
            return "models"
        if path in ("/v1/chat/completions", "/chat/completions"):
            return "chat"
        return None

    def do_GET(self):
        route = self._route()
        if route == "models":
            self._json({"object": "list", "data": [{"id": m, "object": "model"} for m in MODELS]})
        elif route == "unauthorized":
            self._json({"error": {"message": "Chiave API non valida.", "type": "invalid_request_error"}}, status=401)
        else:
            self._json({"error": {"message": "percorso sconosciuto: " + self.path}}, status=404)

    def do_POST(self):
        route = self._route()
        if route == "unauthorized":
            self._json({"error": {"message": "Chiave API non valida.", "type": "invalid_request_error"}}, status=401)
            return
        if route != "chat":
            self._json({"error": {"message": "percorso sconosciuto: " + self.path}}, status=404)
            return

        length = int(self.headers.get("Content-Length", 0))
        raw = self.rfile.read(length) if length else b"{}"
        try:
            request = json.loads(raw)
        except json.JSONDecodeError:
            request = {}

        model = request.get("model", "modello-di-prova")

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "keep-alive")
        # Senza questo, il server non puo' mandare i pezzi a mano a mano.
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()

        def send(payload):
            data = f"data: {json.dumps(payload)}\n\n".encode()
            self.wfile.write(f"{len(data):X}\r\n".encode() + data + b"\r\n")
            self.wfile.flush()

        def chunk(delta, finish=None):
            return {
                "id": "chatcmpl-mock",
                "object": "chat.completion.chunk",
                "model": model,
                "choices": [{"index": 0, "delta": delta, "finish_reason": finish}],
            }

        # Un pezzo di ragionamento, come fanno OpenRouter e DeepSeek.
        send(chunk({"role": "assistant", "reasoning": "Devo elencare tre punti. "}))
        time.sleep(0.2)

        words = ANSWER.split(" ")
        for index, word in enumerate(words):
            text = word if index == 0 else " " + word
            send(chunk({"content": text}))
            time.sleep(0.03)

        send(chunk({}, finish="stop"))
        send({
            "id": "chatcmpl-mock",
            "object": "chat.completion.chunk",
            "model": model,
            "choices": [],
            "usage": {"prompt_tokens": 24, "completion_tokens": len(words), "total_tokens": 24 + len(words)},
        })

        done = b"data: [DONE]\n\n"
        self.wfile.write(f"{len(done):X}\r\n".encode() + done + b"\r\n")
        self.wfile.write(b"0\r\n\r\n")
        self.wfile.flush()


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8787
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"mock OpenAI su http://127.0.0.1:{port}/v1", flush=True)
    server.serve_forever()
