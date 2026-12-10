from __future__ import annotations

import logging
import time
from dataclasses import dataclass, field
from datetime import datetime
from typing import Iterator

import httpx

from ..config import settings

log = logging.getLogger("kursim.scrapers")

# Normalised categories used for matching across stores.
CATEGORY_WORDS = {
    "jacket": ["jacket", "puffer", "bomber", "blazer", "xhaket", "parka", "gilet"],
    "coat": ["coat", "trench", "pallto"],
    "jeans": ["jean", "denim", "xhins"],
    "pants": ["trouser", "pant", "jogger", "chino", "pantallon", "cargo"],
    "knit": ["knit", "sweater", "jumper", "cardigan", "pullover", "thurur"],
    "shirt": ["shirt", "këmish", "kemish", "blouse"],
    "tee": ["t-shirt", "tshirt", "tee", "top", "bluz"],
    "dress": ["dress", "fustan"],
    "skirt": ["skirt", "fund"],
    "shoes": ["sneaker", "trainer", "shoe", "boot", "atlete", "këpuc", "kepuc", "sandal", "loafer"],
    "bag": ["bag", "çant", "cant", "tote"],
}


def guess_category(*texts: str | None) -> str | None:
    blob = " ".join(t.lower() for t in texts if t)
    for cat, words in CATEGORY_WORDS.items():
        if any(w in blob for w in words):
            return cat
    return None


@dataclass
class ScrapedProduct:
    external_id: str
    name: str
    url: str
    price: float
    original_price: float | None = None
    currency: str = "EUR"
    image_url: str | None = None
    color: str | None = None
    composition: str | None = None
    gender: str | None = None
    category: str | None = None
    sizes_in_stock: list[str] | None = None
    # Only the demo scraper fills this (backfilled history for testing).
    history: list[tuple[datetime, float, float | None]] = field(default_factory=list)


class BaseScraper:
    """Subclass and implement `scrape()`. One instance per store config entry."""

    def __init__(self, store_slug: str, options: dict):
        self.store_slug = store_slug
        self.options = options
        self._last_request = 0.0
        self.client = httpx.Client(
            timeout=20,
            follow_redirects=True,
            headers={
                "User-Agent": options.get("user_agent", settings.user_agent),
                "Accept": "application/json, text/html;q=0.9",
                "Accept-Language": options.get("accept_language", "en"),
            },
        )

    def get(self, url: str, **kw) -> httpx.Response:
        wait = settings.request_delay_seconds - (time.monotonic() - self._last_request)
        if wait > 0:
            time.sleep(wait)
        for attempt in range(3):
            self._last_request = time.monotonic()
            try:
                r = self.client.get(url, **kw)
                if r.status_code in (429, 503):
                    time.sleep(5 * (attempt + 1))
                    continue
                r.raise_for_status()
                return r
            except httpx.TransportError as e:
                log.warning("%s: %s (attempt %d)", self.store_slug, e, attempt + 1)
                time.sleep(2 * (attempt + 1))
        raise RuntimeError(f"{self.store_slug}: giving up on {url}")

    def scrape(self) -> Iterator[ScrapedProduct]:
        raise NotImplementedError

    def close(self) -> None:
        self.client.close()
