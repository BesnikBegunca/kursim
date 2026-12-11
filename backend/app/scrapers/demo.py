"""Offline demo data so the app works end-to-end before the real scrapers are tuned.
Includes a fake sale, a real sale and a "lowest in 90 days" case.
"""

from __future__ import annotations

import random
from datetime import datetime, timedelta, timezone
from typing import Iterator

from .base import BaseScraper, ScrapedProduct

# (store, id, name, category, color, composition, usual price, scenario)
CATALOG = [
    ("zara", "z1", "Hooded puffer jacket", "jacket", "Black", "100% polyester", 29.95, "fake"),
    ("pullandbear", "p1", "Hooded puffer jacket", "jacket", "Black", "100% polyester", 25.99, "flat"),
    ("bershka", "b1", "Short hooded puffer jacket", "jacket", "Black", "100% polyester", 27.99, "flat"),
    ("reserved", "r1", "Padded hooded jacket", "jacket", "Black", "100% nylon", 34.99, "flat"),
    ("lcwaikiki", "l1", "Basic hooded puffer jacket", "jacket", "Navy", "100% polyester", 22.99, "flat"),
    ("mango", "m1", "Long wool coat", "coat", "Camel", "70% wool 30% polyamide", 99.99, "real"),
    ("zara", "z2", "Wool blend long coat", "coat", "Camel", "60% wool 40% polyester", 89.95, "flat"),
    ("pullandbear", "p2", "Wide leg jeans", "jeans", "Blue", "100% cotton", 29.99, "lowest"),
    ("bershka", "b2", "Wide leg jeans", "jeans", "Blue", "99% cotton 1% elastane", 25.99, "flat"),
    ("stradivarius", "s1", "Knit sweater", "knit", "Ecru", "50% acrylic 50% polyester", 22.99, "real"),
    ("mango", "m2", "Knitted sweater", "knit", "Ecru", "100% cotton", 35.99, "fake"),
    ("bershka", "b3", "Platform sneakers", "shoes", "White", None, 35.99, "real"),
    ("massimodutti", "md1", "Linen shirt", "shirt", "White", "100% linen", 49.95, "flat"),
    ("zara", "z3", "Linen blend shirt", "shirt", "White", "55% linen 45% cotton", 29.95, "real"),
]

STORE_URL = {
    "zara": "https://www.zara.com", "pullandbear": "https://www.pullandbear.com",
    "bershka": "https://www.bershka.com", "stradivarius": "https://www.stradivarius.com",
    "mango": "https://shop.mango.com", "massimodutti": "https://www.massimodutti.com", "lcwaikiki": "https://www.lcw.com", "reserved": "https://www.reserved.com",
}


def _history(usual: float, scenario: str, now: datetime, rnd: random.Random):
    """Returns (history, today_price, today_original)."""
    days = 120
    hist = []
    for d in range(days, 0, -1):
        at = now - timedelta(days=d)
        price, orig = usual, None
        if 72 <= d <= 84:          # an old genuine sale for everyone
            price = round(usual * 0.93, 2)
        if scenario == "fake" and 1 <= d <= 9:
            price = round(usual * 1.33 + 0.01, 2)   # pushed up before the "sale"
        hist.append((at, price, orig))
    if scenario == "fake":
        return hist, usual, round(usual * 1.33 + 0.01, 2)
    if scenario == "real":
        return hist, round(usual * 0.6, 2), usual
    if scenario == "lowest":
        return hist, round(usual * 0.925 - 0.2, 2), None
    return hist, usual, None


class DemoScraper(BaseScraper):
    def scrape(self) -> Iterator[ScrapedProduct]:
        now = datetime.now(timezone.utc).replace(tzinfo=None)
        rnd = random.Random(42)
        for store, pid, name, cat, color, comp, usual, scenario in CATALOG:
            if store != self.store_slug:
                continue
            hist, price, orig = _history(usual, scenario, now, rnd)
            yield ScrapedProduct(
                external_id=pid, name=name, url=f"{STORE_URL[store]}/demo/{pid}", price=price,
                original_price=orig, color=color, composition=comp, gender="women", category=cat,
                sizes_in_stock=["S", "M", "L"], history=hist,
            )
