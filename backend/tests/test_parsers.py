"""Parsers tested against the real JSON shapes the stores return (trimmed)."""
from app.scrapers.inditex import ItxRestScraper, ZaraScraper
from app.scrapers.mango import PRODUCT_RE, _find_original
from app.scrapers.base import guess_category, guess_gender


def test_zara_component():
    s = ZaraScraper("zara", {})
    comp = {
        "id": 605237606, "type": "Product", "name": "80% DOWN 20% FEATHER FILLED PUFFER JACKET",
        "price": 15900, "sectionName": "WOMAN", "familyName": "ANORAK", "subfamilyName": "B.SHORT-OUTWEAR",
        "detail": {"colors": [{"name": "Black", "price": 15900, "oldPrice": 19900, "xmedia": [
            {"type": "image", "url": "https://static.zara.net/a/08073045800-p.jpg?ts=1&w={width}"}]}]},
        "seo": {"keyword": "puffer-jacket-80-down", "seoProductId": "08073044"},
    }
    p = s._parse(comp, "https://www.zara.com/xk/en", "WOMAN", "/WOMAN/COLLECTION/PUFFERS")
    assert p.price == 159.0 and p.original_price == 199.0
    assert p.image_url.endswith("w=750")
    assert p.url == "https://www.zara.com/xk/en/puffer-jacket-80-down-p08073044.html"
    assert p.gender == "women" and p.category == "jacket"


def test_itx_product():
    s = ItxRestScraper("bershka", {"host": "https://www.bershka.com", "store_id": 1, "country": "xk"})
    prod = {
        "id": 247654194, "name": "Xhinse tejet të gjera", "nameEn": "Super baggy jeans",
        "sectionNameEN": "WOMEN",
        "bundleProductSummaries": [{"detail": {
            "colors": [{"name": "Light blue", "sizes": [
                {"name": "32", "price": "2999", "oldPrice": None, "visibilityValue": "SHOW", "isBuyable": True},
                {"name": "34", "price": "2999", "oldPrice": None, "visibilityValue": "SHOW", "isBuyable": False}]}],
            "xmedia": [{"xmediaItems": [{"medias": [{"extraInfo": {
                "deliveryUrl": "https://static.bershka.net/assets/public/x/04778054426-r.jpg"}}]}]}],
            "familyInfo": {"familyName": "Trousers"}, "subfamilyInfo": {"subFamilyName": "Jeans"},
            "composition": [{"part": "1", "composition": [{"name": "cotton", "percentage": "100"}]}],
        }}],
    }
    p = s._parse(prod, "/WOMEN/NEW COLLECTION/Jeans/Wide leg")
    assert p.price == 29.99 and p.original_price is None
    assert p.sizes_in_stock == ["32"]
    assert p.image_url.startswith("https://static.bershka.net/")
    assert p.url == "https://www.bershka.com/xk/xhinse-tejet-te-gjera-c0p247654194.html"
    assert p.category == "jeans" and p.gender == "women" and p.composition == "100% cotton"


def test_mango_url_and_prices():
    m = PRODUCT_RE.search("https://shop.mango.com/al/en/p/women/coats/coats/midi-faux-fur-coat/47011463/37/00")
    assert m["ref"] == "47011463" and m["color"] == "37" and m["slug"] == "midi-faux-fur-coat"
    entry = {"default": {"price": 59.99, "type": "PVP"}, "previous": {"price": 99.99}}
    assert _find_original(entry, 59.99) == 99.99
    assert _find_original({"default": {"price": 149.99}}, 149.99) is None


def test_guessers():
    assert guess_category("Basic T-shirt") == "tee"
    assert guess_category("Hooded sweatshirt") == "sweatshirt"
    assert guess_category("Wool coat") == "coat"
    assert guess_gender("/MAN/Shirts") == "men" and guess_gender("kids/girls") == "kids"


def test_image_blend():
    import numpy as np
    from app.embed import to_bytes
    from app.matching import blend_with_image

    a = to_bytes(np.array([1.0, 0.0, 0.0]))
    b = to_bytes(np.array([0.99, 0.05, 0.0]))
    c = to_bytes(np.array([0.0, 1.0, 0.0]))
    assert blend_with_image(80, a, b) > 80          # same picture boosts
    assert blend_with_image(80, a, c) < 50          # different picture lowers
    assert blend_with_image(80, None, b) == 80      # no picture: text only


def test_pages_and_live(tmp_path):
    from fastapi.testclient import TestClient
    from app.main import app
    c = TestClient(app)
    assert "privatësisë" in c.get("/privacy").text
    assert "Ndihmë" in c.get("/support").text
