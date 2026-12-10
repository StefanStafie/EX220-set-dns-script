# src/router.py

import os
from playwright.sync_api import sync_playwright, TimeoutError as PlaywrightTimeoutError


class TPLinkEX220:
    def __init__(self):
        self.address = os.getenv("ROUTER_URL", "http://192.168.1.1")
        self.password = os.environ["ROUTER_PASSWORD"]

        self.primary_dns = "192.168.1.134"
        self.secondary_dns = "0.0.0.0"

    @staticmethod
    def fill_ip(locator, address):
        octets = address.split(".")

        if len(octets) != 4:
            raise ValueError(f"Invalid IP address: {address}")

        if len(locator.all()) != 4:
            raise RuntimeError("Expected exactly four IP address inputs")

        for index, octet in enumerate(octets):
            locator.nth(index).fill(octet)

    def configure(self):
        with sync_playwright() as playwright:
            browser = playwright.chromium.launch(headless=True)

            context = browser.new_context(
                ignore_https_errors=True
            )

            page = context.new_page()
            page.set_default_timeout(60000)

            try:
                print(f"Connecting to router: {self.address}")

                page.goto(self.address, wait_until="domcontentloaded")

                # 1. Enter password
                page.locator("#pc-login-password").fill(self.password)

                # 2. Login
                page.locator("#pc-login-btn").click()

                page.wait_for_selector("#advanced")


                # 3. Advanced
                page.locator("#advanced").click()

                # 4. Expand Network
                page.locator("#internet").click()
                print("Successfully logged in")

                page.wait_for_selector('a.click[url="dhcp.htm"]')
                print("Successfully logged in")

                # 5. Open LAN Settings
                page.locator('a.click[url="dhcp.htm"]').click()
                print("Successfully logged in")

                page.locator(".dnsserver1-address-cell").first.wait_for()

                # 6. Set primary DNS
                self.fill_ip(
                    page.locator(".dnsserver1-address-cell"),
                    self.primary_dns
                )

                # 7. Set secondary DNS
                self.fill_ip(
                    page.locator(".dnsserver2-address-cell"),
                    self.secondary_dns
                )

                # 8. Save
                page.locator("#saveIPv4Ng").click()

                # Allow the router to process the configuration
                page.wait_for_timeout(2500)

                print("DNS settings submitted successfully")

                # Verify the values currently displayed
                primary = ".".join(
                    page.locator(".dnsserver1-address-cell").evaluate_all(
                        "(elements) => elements.map(e => e.value)"
                    )
                )

                secondary = ".".join(
                    page.locator(".dnsserver2-address-cell").evaluate_all(
                        "(elements) => elements.map(e => e.value)"
                    )
                )

                if primary != self.primary_dns:
                    raise RuntimeError(
                        f"Primary DNS verification failed: {primary}"
                    )

                if secondary != self.secondary_dns:
                    raise RuntimeError(
                        f"Secondary DNS verification failed: {secondary}"
                    )

                print(f"Primary DNS: {primary}")
                print(f"Secondary DNS: {secondary}")

                # 9 logout
                page.locator("#topLogout").click()
                page.wait_for_timeout(2500)

                page.locator("button.btn-msg-ok.btn-confirm").click();
                page.wait_for_timeout(2500)
                print("logout")
            finally:
                context.close()
                browser.close()