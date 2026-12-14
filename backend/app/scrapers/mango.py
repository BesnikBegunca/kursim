"""Mango: every product comes from the public product sitemap (the Albanian English site,
which carries the same assortment as Kosovo), and its price for Kosovo from Mango's
own price API (the one its product pages call).

options: sitemap_locale ('en-al'), country_iso ('XK'), site_path ('/xk/en/'), max_products.
"""

from __future__ import annotations

import logging
import re
from typing import Iterator

from .base import BaseScraper, ScrapedProduct, guess_category, guess_gender

log = logging.getLogger("kursim.scrapers.mango")

LOC_RE = re.compile(r"<loc>([^<]+)</loc>")
# https://shop.mango.com/al/en/p/women/coats/coats/midi-faux-fur-coat/47011463/37/00
PRODUCT_RE = re.compile(r"/p/(?P<path>.+)/(?P<slug>[^/]+)/(?P<ref>\d{8})/(?P<color>[A-Z0-9]{2})/\d+$")


SALE_KEY = re.compile(r"previous|crossed|original|old|initial|strike", re.I)


def _find_original(entry, price: float) -> float | None:
    """Mango marks sales with extra price fields; take the highest price found under a
    key that means 'previous / crossed-out / original' (at any depth)."""
    best = None
    stack = [(entry, False)]
    while stack:
        node, marked = stack.pop()
        items = node.items() if isinstance(node, dict) else enumerate(node) if isinstance(node, list) else []
        for k, v in items:
            hit = marked or (isinstance(k, str) and bool(SALE_KEY.search(k)))
            if isinstance(v, (dict, list)):
                stack.append((v, hit))
            elif hit and isinstance(v, (int, float)) and not isinstance(v, bool) and v > price:
                best = max(best or 0, float(v))
    return best


class MangoScraper(BaseScraper):
    def scrape(self) -> Iterator[ScrapedProduct]:
        o = self.options
        locale = o.get("sitemap_locale", "en-al")
        country_iso = o.get("country_iso", "XK")
        site_path = o.get("site_path", "/xk/en/")
        index = self.get_text("https://shop.mango.com/sitemap.xml")
        maps = [u for u in LOC_RE.findall(index) if f"sitemap-products_{locale}" in u]
        log.info("mango: %d product sitemaps", len(maps))

        products: dict[str, dict] = {}
        for sm in maps:
            try:
                xml = self.get_text(sm)
            except RuntimeError as e:
                log.warning("mango sitemap %s: %s", sm, e)
                continue
            for loc in LOC_RE.findall(xml):
                m = PRODUCT_RE.search(loc)
                if m and m["ref"] not in products:
                    products[m["ref"]] = {**m.groupdict(), "loc": loc}
        images = self._images(index, locale)
        refs = list(products)
        limit = int(o.get("max_products") or 0)
        if limit:
            refs = refs[:limit]
        log.info("mango: %d products", len(refs))

        for ref in refs:
            info = products[ref]
            try:
                prices = self.get_json(
                    "https://online-orchestrator.mango.com/v4/prices/products",
                    params={"channelId": "shop", "countryIso": country_iso, "productId": ref},
                )
            except RuntimeError:
                continue  # not sold in this country
            if not isinstance(prices, dict) or not prices:
                continue
            color = info["color"] if info["color"] in prices else next(iter(prices))
            entry = prices[color] or {}
            default = entry.get("default") or next(iter(entry.values()), {}) if isinstance(entry, dict) else {}
            price = default.get("price") if isinstance(default, dict) else None
            if not price:
                continue
            price = round(float(price), 2)
            name = info["slug"].replace("-", " ").strip().capitalize()
            path = info["path"].replace("-", " ")
            yield ScrapedProduct(
                external_id=ref,
                name=name,
                url=info["loc"].replace("/al/en/", site_path),
                price=price,
                original_price=_find_original(entry, price),
                currency=default.get("currency", "EUR") if isinstance(default, dict) else "EUR",
                image_url=(images.get(ref) or [f"https://media.mango.com/is/image/punto/{ref}-{color}-002"])[0] + "?wid=750",
                images=[u + "?wid=750" for u in images.get(ref, [])[:6]] or None,
                gender=guess_gender(info["path"].split("/")[0]),
                category=guess_category(name, path),
            )

    def _images(self, index: str, locale: str) -> dict[str, list[str]]:
        """ref -> picture URLs, from Mango's image sitemaps (front picture first)."""
        out: dict[str, list[str]] = {}
        for sm in [u for u in LOC_RE.findall(index) if f"sitemap-images_{locale}" in u]:
            try:
                xml = self.get_text(sm)
            except RuntimeError:
                continue
            for block in xml.split("<url>")[1:]:
                m = PRODUCT_RE.search((LOC_RE.findall(block) or [""])[0])
                if not m or m["ref"] in out:
                    continue
                pics = re.findall(r"<image:loc>([^<]+)</image:loc>", block)
                pics = [p for p in pics if f"{m['ref']}-{m['color']}-" in p] or pics
                pics.sort(key=lambda u: (not u.endswith("-002"), not u.endswith("-001"), u))
                out[m["ref"]] = pics
        log.info("mango: pictures for %d products", len(out))
        return out
