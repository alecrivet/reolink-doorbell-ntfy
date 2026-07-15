# reolink-doorbell-ntfy

Get a **desktop/phone notification when someone presses your Reolink doorbell** —
using push events (no polling, no cloud), a self-hosted [ntfy](https://ntfy.sh)
server, and any ntfy client (including an included native-Windows-toast script).

```
  button press
      │
      ▼
  Reolink doorbell ──(Baichuan push, TCP :9000)──► doorbell-notify service
                                                        │  (reolink_aio; fires on
                                                        │   visitor_detected edge)
                                                        ▼
                                                   ntfy server ──► your devices
                                                   (self-hosted)   • Windows toast
                                                                   • Android / iOS app
                                                                   • web app / CLI
```

## Why this exists

Reolink's own notifications go through their cloud and app. This keeps everything
**local**: the doorbell's button-press event is read directly over Reolink's
**Baichuan** protocol (the same mechanism Home Assistant uses), so it works even
when the doorbell's HTTP API and ONVIF are disabled — nothing needs to be enabled
on the device, and no press data leaves your network.

## What you need

- A **Reolink doorbell** reachable on your LAN with the Baichuan port (`9000`) open
  (it is by default). Tested on the **Video Doorbell WiFi (D340W)**; other Reolink
  doorbells supported by [`reolink_aio`](https://github.com/starkillerOG/reolink_aio)
  should work.
- A **Linux host with Docker** on the same LAN (a Raspberry Pi, NAS, mini-PC, etc.).
- Somewhere to **receive** notifications: the included Windows client, or the
  official ntfy [Android](https://ntfy.sh/subscribe/phone/) / iOS / web apps.
- Optional but recommended: [Tailscale](https://tailscale.com) so you can keep the
  ntfy server private and still receive alerts away from home.

## Repo layout

```
server/
  ntfy/            # self-hosted ntfy server (Docker Compose)
  doorbell-notify/ # the listener: doorbell push -> ntfy  (Docker Compose)
windows-client/    # optional: native Windows toast subscriber
```

## Setup

### 1. Run an ntfy server

If you already have an ntfy instance (or want to use `ntfy.sh`), skip this and just
note your server URL. Otherwise:

```bash
cd server/ntfy
cp server.yml.example server.yml
# edit server.yml: set base-url to your server's URL (e.g. http://100.x.x.x:8082)
docker compose up -d
curl http://localhost:8082/v1/health     # -> {"healthy":true}
```

> **Keep it private.** Bind the port to your VPN/Tailscale IP (see the comment in
> `compose.yaml`), and/or enable [ntfy auth](https://docs.ntfy.sh/config/#access-control).
> On top of that, the **topic name acts as a shared secret** — use a random one.

Generate a random topic:
```bash
echo "doorbell-$(head -c6 /dev/urandom | base32 | tr A-Z a-z | tr -d =)"
```

### 2. Run the doorbell listener

```bash
cd server/doorbell-notify
cp .env.example .env
# edit .env: doorbell IP + RAW password, and your NTFY_URL (server + topic)
docker compose up -d --build
docker logs -f doorbell-notify
```

You should see `subscribed to doorbell push events (...)`. Press the doorbell and
watch for `DOORBELL PRESSED -> notification sent (ntfy 200)`.

> **Password gotcha:** use the *raw* password. If you copied it from an RTSP URL it
> may be URL-encoded (`%40` → `@`, etc.) — decode it in `.env`.

### 3. Receive notifications

- **Phone:** install the ntfy app, add your server URL, subscribe to the topic. Done.
- **Windows:** see [`windows-client/`](windows-client/) for a background subscriber
  that shows native toasts and starts at logon.

## Configuration reference

`server/doorbell-notify/.env`:

| Variable | Required | Description |
|---|---|---|
| `DOORBELL_IP` | yes | Doorbell LAN IP (give it a DHCP reservation) |
| `DOORBELL_USER` | yes | Usually `admin` |
| `DOORBELL_PASS` | yes | **Raw** (URL-decoded) password |
| `DOORBELL_CHANNEL` | no | `0` for a standalone doorbell |
| `NTFY_URL` | yes | `http://<server>:<port>/<topic>` |
| `NTFY_TOKEN` | no | Bearer token if your ntfy requires auth |
| `TITLE` / `MESSAGE` | no | Notification text |
| `CLICK_URL` | no | Opened when the notification is tapped (e.g. a camera dashboard) |

## How it works

`listener.py` uses `reolink_aio` to open a persistent Baichuan subscription to the
doorbell. On a button press the library flips `visitor_detected(channel)` to `True`;
the listener detects that rising edge and POSTs a message to your ntfy topic. It
keeps the subscription alive with a periodic keepalive and reconnects with backoff
on any failure.

## Security notes

- No credentials are committed. Real config lives in `.env` / `config.ps1` /
  `server.yml`, all git-ignored — only `*.example` templates are in the repo.
- Treat the **topic name as a secret** and prefer a private transport (LAN-only bind,
  VPN/Tailscale, or ntfy auth). Anyone who can reach the topic can read your alerts.

## Credits

- [`reolink_aio`](https://github.com/starkillerOG/reolink_aio) — Reolink/Baichuan client
- [ntfy](https://ntfy.sh) — self-hosted pub/sub notifications

## License

MIT — see [LICENSE](LICENSE).
