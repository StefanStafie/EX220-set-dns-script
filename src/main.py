# src/main.py

import time
import logging
import os

from router import TPLinkEX220

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    handlers=[
        logging.StreamHandler()
    ]
)

INTERVAL = int(os.getenv("CHECK_INTERVAL", "300"))

router = TPLinkEX220()

logging.info("TP-Link EX220 DNS Keeper started")
logging.info("Check interval: %s seconds", INTERVAL)

while True:
    try:
        router.configure()

        logging.info("DNS configuration completed successfully")

        time.sleep(INTERVAL)

    except KeyboardInterrupt:
        logging.info("Stopping DNS Keeper")
        break

    except Exception:
        logging.exception("DNS configuration failed")
        time.sleep(INTERVAL)