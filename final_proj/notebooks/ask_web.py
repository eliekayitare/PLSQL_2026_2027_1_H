"""
ask_web.py - a simple web page for asking the system questions.

Run from the notebooks folder, with the venv active and Ollama running:
    python ask_web.py
then open http://localhost:8000 in your browser. Stop it with Ctrl+C.

Uses only Python's built-in web server (no extra packages). It listens on
this computer only (127.0.0.1), so nobody else on the network can reach it.
"""

import json
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

from ask_core import Assistant

HOST, PORT = "127.0.0.1", 8000

PAGE = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Ask the Traffic System</title>

</head>
<body>
<main>
  <h1>Ask the Traffic System</h1>
  <p class="sub">Answers come only from the system's own data: I-94 traffic 2012&ndash;2018,
  forecasts for 1&ndash;7 October 2018, jam alerts, permits and the data load.</p>
  <form id="f">
    <input id="q" placeholder="e.g. How busy will it be on 2 October 2018 at 5pm?" autocomplete="off" autofocus>
    <button id="go">Ask</button>
  </form>
  <div class="examples" id="ex"></div>
  <div id="log"></div>
</main>
<script>
const EXAMPLES = [
  "Which prediction method is more accurate?",
  "How much lighter is traffic on public holidays?",
  "Does heavy rain reduce traffic?",
  "What is the weather tomorrow?"
];
const form = document.getElementById("f"), input = document.getElementById("q"),
      go = document.getElementById("go"), log = document.getElementById("log");
const LABELS = { answered: "answered", unrelated: "off-topic", no_data: "no data",
                 refused: "refused", error: "error" };

EXAMPLES.forEach(text => {
  const b = document.createElement("button");
  b.type = "button"; b.textContent = text;
  b.onclick = () => { input.value = text; form.requestSubmit(); };
  document.getElementById("ex").appendChild(b);
});

form.addEventListener("submit", async (e) => {
  e.preventDefault();
  const question = input.value.trim();
  if (!question) return;
  go.disabled = true; go.textContent = "Thinking...";
  const card = document.createElement("div");
  card.className = "item";
  const q = document.createElement("div"); q.className = "q"; q.textContent = question;
  const a = document.createElement("div"); a.className = "a"; a.textContent = "...";
  card.append(q, a); log.prepend(card);
  try {
    const res = await fetch("/ask", { method: "POST", headers: { "Content-Type": "application/json" },
                                      body: JSON.stringify({ question }) });
    const r = await res.json();
    a.textContent = r.answer;
    const tag = document.createElement("span"); tag.className = "tag";
    tag.textContent = LABELS[r.status] || r.status; q.appendChild(tag);
    if (r.status !== "answered") card.classList.add("refused");
    if (r.sql) {
      const d = document.createElement("details"), s = document.createElement("summary"),
            p = document.createElement("pre");
      s.textContent = "SQL used"; p.textContent = r.sql; d.append(s, p); card.appendChild(d);
    }
  } catch (err) {
    a.textContent = "Could not reach the server. Is ask_web.py still running?";
    card.classList.add("refused");
  }
  go.disabled = false; go.textContent = "Ask"; input.value = ""; input.focus();
});
</script>
</body>
</html>"""

assistant = None
lock = threading.Lock()   # one question at a time on the single Oracle connection


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, body, content_type):
        data = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path in ("/", "/index.html"):
            self._send(200, PAGE, "text/html; charset=utf-8")
        else:
            self._send(404, "Not found", "text/plain")

    def do_POST(self):
        if self.path != "/ask":
            return self._send(404, "Not found", "text/plain")
        try:
            length = int(self.headers.get("Content-Length", 0))
            question = json.loads(self.rfile.read(length) or b"{}").get("question", "")
        except (ValueError, AttributeError):
            return self._send(400, json.dumps({"status": "error", "answer": "Bad request."}), "application/json")
        with lock:
            result = assistant.ask(question)
        print(f"[{result['status']}] {result['question']}")
        self._send(200, json.dumps(result), "application/json")

    def log_message(self, *args):   # keep the terminal quiet
        pass


def main():
    global assistant
    print("Connecting to Oracle as the read-only AI user...")
    assistant = Assistant()
    server = HTTPServer((HOST, PORT), Handler)
    print(f"Open http://localhost:{PORT} in your browser. Press Ctrl+C to stop.")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
        assistant.close()
        print("Stopped.")


if __name__ == "__main__":
    main()
