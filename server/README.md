# Elementa Online Relay Server

Server WebSocket ringan untuk bermain **Elementa 2 Pemain beda jaringan (internet)** hanya dengan **kode room 4 angka** (tanpa IP & tanpa port forwarding).

## Cara Deploy Gratis (Render.com — 2 Menit)
1. Push folder `server/` ini ke GitHub.
2. Buka https://render.com → **New +** → **Web Service** → pilih repo ini.
3. Isi pengaturan:
   - **Root Directory**: `server`
   - **Build Command**: `npm install`
   - **Start Command**: `npm start`
   - **Instance Type**: **Free**
4. Setelah aktif, salin URL layananmu (misal `https://elementa-relay.onrender.com`), ubah `https://` menjadi `wss://`, lalu masukkan ke `RELAY_URL` di `scripts/net/net.gd`:
   ```gdscript
   const RELAY_URL := "wss://elementa-relay.onrender.com"
   ```

## Uji Lokal di Komputer Sendiri
```bash
cd server
npm install
npm start
```
Lalu isi `RELAY_URL := "ws://127.0.0.1:8080"` di `scripts/net/net.gd`.
