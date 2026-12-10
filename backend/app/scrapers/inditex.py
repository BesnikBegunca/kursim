"""Inditex stores: Zara, and the itxrest family (Bershka, Pull&Bear, Stradivarius, Massimo Dutti).

These read the same JSON the stores' own websites load. Endpoints and IDs change from time
to time and differ per country, so every ID lives in stores.yaml. Open the store's website,
DevTools → Network → filter "products" / "itxrest", and copy the IDs you see there.
"""

from __future__ import annotations

from typing import Iterator

from .base import BaseScraper, ScrapedProduct, guess_category


def _cents(v) -> float | None:
    if v in (None, "", 0, "0"):
        return None
    try:
        return round(int(v) / 100, 2)
    except (TypeError, ValueError):
        return None


class ZaraScraper(BaseScraper):
    """options: country (e.g. 'al'), lang ('en'), category_ids: [..], gender."""

    def scrape(self) -> Iterator[ScrapedProduct]:
        cc, lang = self.options["country"], self.options.get("lang", "en")
        base = f"https://www.zara.com/{cc}/{lang}"
        for cat in self.options["category_ids"]:
            data = self.get(f"{base}/category/{cat}/products", params={"ajax": "true"}).json()
            for group in data.get("productGroups", []):
                for el in group.get("elements", []):
                    for c in el.get("commercialComponents", []) or []:
                        p = self._parse(c, base)
                        if p:
                            yield p

    def _parse(self, c: dict, base: str) -> ScrapedProduct | None:
        if c.get("type") not in (None, "Product"):
            return None
        colors = (c.get("detail") or {}).get("colors") or [{}]
        col = colors[0]
        price = _cents(col.get("price") or c.get("price"))
        if not price:
            return None
        seo = c.get("seo") or {}
        url = f"{base}/{seo.get('keyword', 'p')}-p{seo.get('seoProductId', c.get('id'))}.html"
        img = None
        media = (col.get("xmedia") or c.get("xmedia") or [])
        if media:
            m = media[0]
            img = (m.get("url") or "").replace("{width}", "750") or None
            if not img and m.get("path"):
                img = f"https://static.zara.net/photos//{m['path']}/w/750/{m['name']}.jpg?ts={m.get('timestamp', '')}"
        name = c.get("name", "").strip()
        return ScrapedProduct(
            external_id=str(c.get("id")),
            name=name,
            url=url,
            price=price,
            original_price=_cents(col.get("oldPrice") or c.get("oldPrice")),
            image_url=img,
            color=col.get("name"),
            gender=self.options.get("gender"),
            category=guess_category(name, c.get("familyName"), c.get("subfamilyName")),
        )


class ItxRestScraper(BaseScraper):
    """Bershka / Pull&Bear / Stradivarius / Massimo Dutti.

    options: host ('https://www.bershka.com'), store_id, catalog_id, language_id,
             category_ids: [..], product_url_prefix ('https://www.bershka.com/xk/'), gender.
    """

    BATCH = 40

    def scrape(self) -> Iterator[ScrapedProduct]:
        o = self.options
        root = f"{o['host']}/itxrest/3/catalog/store/{o['store_id']}/{o['catalog_id']}"
        params = {"languageId": o.get("language_id", -1), "appId": 1}
        for cat in o["category_ids"]:
            ids = self.get(f"{root}/category/{cat}/product", params=params).json().get("productIds", [])
            for i in range(0, len(ids), self.BATCH):
                chunk = ",".join(str(x) for x in ids[i:i + self.BATCH])
                data = self.get(f"{root}/productsArray", params={**params, "productIds": chunk}).json()
                for prod in data.get("products", []):
                    p = self._parse(prod)
                    if p:
                        yield p

    def _parse(self, prod: dict) -> ScrapedProduct | None:
        summaries = prod.get("bundleProductSummaries") or [prod]
        detail = (summaries[0].get("detail") or {})
        colors = detail.get("colors") or [{}]
        col = colors[0]
        sizes = col.get("sizes") or []
        price = None
        old = None
        in_stock = []
        for s in sizes:
            price = price or _cents(s.get("price"))
            old = old or _cents(s.get("oldPrice"))
            if s.get("visibilityValue", "SHOW") == "SHOW" and s.get("isBuyable", True):
                in_stock.append(s.get("name"))
        if not price:
            return None
        name = (prod.get("name") or "").strip()
        img = None
        xmedia = detail.get("xmedia") or []
        if xmedia and xmedia[0].get("xmediaItems"):
            items = xmedia[0]["xmediaItems"][0].get("medias") or []
            if items:
                img = items[0].get("extraInfo", {}).get("url") or None
        keyword = (prod.get("productUrl") or summaries[0].get("productUrl") or "").strip("/")
        url = (self.options.get("product_url_prefix", self.options["host"] + "/") + keyword) if keyword \
            else self.options["host"]
        return ScrapedProduct(
            external_id=str(prod.get("id")),
            name=name,
            url=url,
            price=price,
            original_price=old,
            image_url=img,
            color=col.get("name"),
            composition=" ".join(
                f"{c.get('percentage', '')} {c.get('name', '')}"
                for part in (detail.get("composition") or []) for c in (part.get("composition") or [])
            ) or None,
            gender=self.options.get("gender"),
            category=guess_category(name, detail.get("familyInfo", {}).get("familyName")),
            sizes_in_stock=[s for s in in_stock if s],
        )
