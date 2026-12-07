const http = require("http");
const { WebSocketServer } = require("ws");

const PORT = process.env.PORT || 8080;

// rooms: code -> { host: ws, guest: ws | null, createdAt: number }
const rooms = new Map();

const server = http.createServer((req, res) => {
  res.writeHead(200, { "Content-Type": "text/plain" });
  res.end(`Elementa Relay OK (active rooms: ${rooms.size})\n`);
});

const wss = new WebSocketServer({ server });

function send(ws, obj) {
  if (ws && ws.readyState === 1) {
    ws.send(JSON.stringify(obj));
  }
}

function cleanupSocket(ws) {
  const code = ws._roomCode;
  if (!code || !rooms.has(code)) return;
  const room = rooms.get(code);
  const other = ws._role === "host" ? room.guest : room.host;
  send(other, { op: "peer_left" });
  rooms.delete(code);
  ws._roomCode = null;
  ws._role = null;
}

wss.on("connection", (ws) => {
  ws._roomCode = null;
  ws._role = null;
  ws._alive = true;

  ws.on("pong", () => {
    ws._alive = true;
  });

  ws.on("message", (raw) => {
    let msg;
    try {
      msg = JSON.parse(raw.toString());
    } catch {
      return;
    }

    if (msg.op === "create") {
      const code = String(msg.code || "").trim();
      if (!code || code.length > 8) {
        send(ws, { op: "error", msg: "Kode room tidak valid." });
        return;
      }
      if (rooms.has(code)) {
        send(ws, { op: "error", msg: "Kode room sudah dipakai. Coba buat ulang." });
        return;
      }
      cleanupSocket(ws);
      rooms.set(code, { host: ws, guest: null, createdAt: Date.now() });
      ws._roomCode = code;
      ws._role = "host";
      send(ws, { op: "created", code });
      return;
    }

    if (msg.op === "join") {
      const code = String(msg.code || "").trim();
      const room = rooms.get(code);
      if (!room) {
        send(ws, { op: "error", msg: `Room ${code} tidak ditemukan.` });
        return;
      }
      if (room.guest) {
        send(ws, { op: "error", msg: `Room ${code} sudah penuh.` });
        return;
      }
      cleanupSocket(ws);
      room.guest = ws;
      ws._roomCode = code;
      ws._role = "guest";
      send(ws, { op: "joined", code });
      send(room.host, { op: "peer_joined", code });
      return;
    }

    if (msg.op === "relay") {
      const code = ws._roomCode;
      if (!code || !rooms.has(code)) return;
      const room = rooms.get(code);
      const target = ws._role === "host" ? room.guest : room.host;
      send(target, { op: "relay", payload: msg.payload });
    }
  });

  ws.on("close", () => cleanupSocket(ws));
  ws.on("error", () => cleanupSocket(ws));
});

// Keep-alive ping setiap 25 detik agar koneksi tidak diputus proxy/router
setInterval(() => {
  wss.clients.forEach((ws) => {
    if (!ws._alive) {
      ws.terminate();
      return;
    }
    ws._alive = false;
    ws.ping();
  });
}, 25000);

server.listen(PORT, () => {
  console.log(`Elementa Relay listening on port ${PORT}`);
});
