"""
Doorbell -> ntfy notifier.

Holds a persistent Reolink Baichuan push subscription to the doorbell and, on a
button press (visitor_detected rising edge), publishes a notification to ntfy.
Reconnects with backoff on any failure. Runs forever.

All configuration comes from environment variables (see .env.example).
"""
import asyncio
import logging
import os

import aiohttp
from reolink_aio.api import Host

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s",
)
log = logging.getLogger("doorbell-notify")

IP = os.environ["DOORBELL_IP"]
USER = os.environ["DOORBELL_USER"]
PW = os.environ["DOORBELL_PASS"]
CH = int(os.environ.get("DOORBELL_CHANNEL", "0"))
NTFY_URL = os.environ["NTFY_URL"].rstrip("/")          # http://host:port/topic
NTFY_TOKEN = os.environ.get("NTFY_TOKEN", "").strip()  # optional bearer token
CLICK_URL = os.environ.get("CLICK_URL", "").strip()    # opened when the toast is clicked
MESSAGE = os.environ.get("MESSAGE", "Someone is at the front door")
TITLE = os.environ.get("TITLE", "Front Door")


def build_headers():
    headers = {"Title": TITLE, "Priority": "max", "Tags": "bell"}
    if CLICK_URL:
        headers["Click"] = CLICK_URL
    if NTFY_TOKEN:
        headers["Authorization"] = f"Bearer {NTFY_TOKEN}"
    return headers


async def notifier(queue):
    """Consume press events and POST them to ntfy, with retries. Never dies."""
    async with aiohttp.ClientSession() as session:
        while True:
            await queue.get()
            headers = build_headers()
            sent = False
            for attempt in range(3):
                try:
                    async with session.post(
                        NTFY_URL,
                        data=MESSAGE.encode("utf-8"),
                        headers=headers,
                        timeout=aiohttp.ClientTimeout(total=10),
                    ) as resp:
                        if resp.status < 300:
                            log.info("notification sent (ntfy %s)", resp.status)
                            sent = True
                            break
                        log.warning("ntfy returned status %s", resp.status)
                except Exception as err:
                    log.warning("ntfy send attempt %s failed: %s", attempt + 1, err)
                await asyncio.sleep(2)
            if not sent:
                log.error("gave up sending notification after retries")


async def run_session(queue):
    """One connect + subscribe lifecycle. Returns/raises to trigger a reconnect."""
    host = Host(IP, USER, PW)
    try:
        await host.get_host_data()
        await host.get_states()
        if not host.is_doorbell(CH):
            log.warning("channel %s does not report as a doorbell", CH)

        state = {"visitor": bool(host.visitor_detected(CH))}

        def on_push(*_args):
            try:
                now = bool(host.visitor_detected(CH))
            except Exception as err:
                log.debug("visitor read error: %s", err)
                return
            if now and not state["visitor"]:
                log.info("DOORBELL PRESSED -> queueing notification")
                queue.put_nowait(None)
            state["visitor"] = now

        host.baichuan.register_callback("doorbell-notify", on_push)
        await host.baichuan.subscribe_events()
        log.info("subscribed to doorbell push events (%s, %s)", host.model, IP)

        beats = 0
        while True:
            await asyncio.sleep(30)
            # keepalive: verifies the push connection and re-subscribes if needed
            await host.baichuan.check_subscribe_events()
            beats += 1
            if beats % 20 == 0:  # ~ every 10 min
                log.info("alive; still subscribed to %s", IP)
    finally:
        try:
            await host.baichuan.unsubscribe_events()
        except Exception:
            pass
        try:
            await host.logout()
        except Exception:
            pass


async def main():
    log.info("doorbell-notify starting; doorbell=%s ntfy=%s", IP, NTFY_URL)
    queue: asyncio.Queue = asyncio.Queue()
    asyncio.create_task(notifier(queue))
    backoff = 5
    while True:
        try:
            await run_session(queue)
        except Exception as err:
            log.error("session error: %s; reconnecting in %ss", err, backoff)
            await asyncio.sleep(backoff)
            backoff = min(backoff * 2, 300)
        else:
            backoff = 5


if __name__ == "__main__":
    asyncio.run(main())
