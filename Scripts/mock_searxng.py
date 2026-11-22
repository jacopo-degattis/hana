#!/usr/bin/env python3
"""Un SearXNG in miniatura, per provare la ricerca di Hana senza servizi esterni.

Risponde a GET /search?q=...&format=json con risultati fissi, nel formato che
SearXNG usa davvero: {"results": [{"title", "url", "content"}]}.

    python3 mock_searxng.py [porta]
"""

import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

RESULTS = [
    {
        "title": "Ollama — GitHub",
        "url": "https://github.com/ollama/ollama",
        "content": "Ollama: get up and running with large language models locally. "
                   "Il repository principale del progetto, con oltre 100.000 stelle.",
    },
    {
        "title": "Ollama — sito ufficiale",
        "url": "https://ollama.com",
        "content": "Scarica Ollama e avvia modelli come Gemma, Llama e Qwen sul tuo computer. "
                   "Supporto nativo per macOS, Linux e Windows.",
    },
    {
        "title": "Ollama 0.40 — note di rilascio",
        "url": "https://github.com/ollama/ollama/releases",
        "content": "Le novità dell'ultima versione: supporto ai tool call, miglioramenti "
                   "alle prestazioni su Apple Silicon e nuova gestione della memoria.",
    },
]


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("searxng: " + (fmt % args) + "\n")

    def do_GET(self):
        parsed = urlparse(self.path)
        query = parse_qs(parsed.query).get("q", [""])[0]
        fmt = parse_qs(parsed.query).get("format", [""])[0]

        if parsed.path.rstrip("/") != "/search":
            self._json({"error": "percorso sconosciuto"}, 404)
            return
        if fmt != "json":
            # SearXNG senza il formato JSON abilitato risponde in HTML: Hana
            # deve saperlo dire, quindi il finto si comporta allo stesso modo.
            self._html()
            return

        print(f"ricerca: «{query}»", flush=True)
        self._json({
            "query": query,
            "number_of_results": len(RESULTS),
            "results": RESULTS,
        })

    def _json(self, payload, status=200):
        body = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _html(self):
        body = b"<html><body>SearXNG</body></html>"
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8899
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"SearXNG finto su http://127.0.0.1:{port}", flush=True)
    server.serve_forever()
