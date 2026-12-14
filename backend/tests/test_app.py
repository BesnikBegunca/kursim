import os
from datetime import datetime, timedelta

os.environ["DATABASE_URL"] = "sqlite:///./test_kursim.db"
os.environ["STORES_FILE"] = os.path.join(os.path.dirname(__file__), "stores_demo.yaml")
os.environ["SCRAPE_WORKERS"] = "1"
if os.path.exists("test_kursim.db"):
    os.remove("test_kursim.db")

from fastapi.testclient import TestClient  # noqa: E402

from app import matching, pricing  # noqa: E402
from app.db import SessionLocal, init_db  # noqa: E402
from app.ingest import run_all  # noqa: E402
from app.main import app  # noqa: E402
from app.models import Product  # noqa: E402
from app.scrapers.jsonld import parse_product  # noqa: E402

NOW = datetime(2026, 12, 10)
H = {"X-Device-Id": "test-device-1"}


def series(prices, original=None):
    start = NOW - timedelta(days=len(prices) - 1)
    pts = [pricing.Point(start + timedelta(days=i), p) for i, p in enumerate(prices)]
    pts[-1].original_price = original
    return pts


# ---------- pricing ----------

def test_fake_sale_after_price_bump():
    prices = [29.95] * 70 + [39.95] * 9 + [29.95] * 10
    v = pricing.evaluate(series(prices, original=39.95), now=NOW)
    assert v.kind == "fake"
    assert v.inflated_from == 39.95
    assert v.usual_price == 29.95


def test_real_sale():
    v = pricing.evaluate(series([99.99] * 60 + [59.99] * 3, original=99.99), now=NOW)
    assert v.kind == "real"
    assert round(v.real_discount_pct) == 40


def test_lowest_in_window():
    v = pricing.evaluate(series([29.99] * 50 + [27.89] * 10 + [29.99] * 20 + [27.54]), now=NOW)
    assert v.kind == "lowest"


def test_not_enough_history():
    assert pricing.evaluate(series([10.0] * 5, original=20), now=NOW).kind == "new"


def test_claimed_sale_same_as_usual_is_fake():
    v = pricing.evaluate(series([19.99] * 60, original=29.99), now=NOW)
    assert v.kind in ("fake", "new")  # price never changed -> no "before" period; never "real"


# ---------- matching ----------

def test_matching_same_vs_different():
    a = Product(name="Hooded puffer jacket", category="jacket", color="Black",
                composition="100% polyester", price=29.95, gender="women")
    b = Product(name="Padded hooded jacket", category="jacket", color="Black",
                composition="100% polyester", price=25.99, gender="women")
    c = Product(name="Wide leg jeans", category="jeans", color="Blue", price=25.99, gender="women")
    assert matching.score(a, b) >= 75
    assert matching.score(a, c) == 0


# ---------- json-ld ----------

def test_jsonld_parser():
    html = """<html><script type="application/ld+json">{"@context":"https://schema.org","@type":"Product",
      "name":"Knitted sweater","sku":"123","image":["https://x/img.jpg"],"color":"Ecru",
      "offers":{"@type":"Offer","price":"21.99","priceCurrency":"EUR"}}</script>
      <span class="old">35,99 €</span></html>"""
    p = parse_product(html, "https://shop/p/123", {"original_price_pattern": r'class="old">([\d,]+)'})
    assert p.price == 21.99 and p.original_price == 35.99 and p.category == "knit"


# ---------- end to end with demo data ----------

def test_end_to_end():
    init_db()
    result = run_all()
    assert all(isinstance(v, int) for v in result.values()), result
    c = TestClient(app)

    s = c.get("/summary").json()
    assert s["products"] == 14 and s["fake"] >= 1 and s["real"] >= 2

    feed = c.get("/products", headers=H).json()
    assert feed and feed[-1]["deal_kind"] == "fake"  # fakes sink to the bottom

    zara = next(p for p in c.get("/products?store=zara&deal=any").json() if "puffer" in p["name"].lower())
    d = c.get(f"/products/{zara['id']}").json()
    assert d["verdict"]["kind"] == "fake"
    assert d["best_alternative"]["product"]["store"]["slug"] in ("pullandbear", "lcwaikiki", "bershka")

    cmp = c.get(f"/products/{zara['id']}/compare").json()
    prices = [a["product"]["price"] for a in cmp["alternatives"]]
    assert prices == sorted(prices) and len(prices) >= 3

    hist = c.get(f"/products/{zara['id']}/history?days=90").json()
    assert len(hist) >= 80

    # watch + alert on price drop
    w = c.post("/watches", json={"product_id": zara["id"], "target_price": 25.0, "size": "XL"}, headers=H)
    assert w.status_code == 200 and not w.json()["reached"]
    with SessionLocal() as db:
        p = db.get(Product, zara["id"])
        p.sizes_in_stock = ["S"]
        db.commit()

    from app.scrapers import demo
    old = list(demo.CATALOG)
    demo.CATALOG[0] = ("zara", "z1", "Hooded puffer jacket", "jacket", "Black", "100% polyester", 24.0, "flat")
    try:
        run_all("zara")
    finally:
        demo.CATALOG[:] = old
    alerts = c.get("/alerts", headers=H).json()
    kinds = {a["kind"] for a in alerts}
    assert "target" in kinds, alerts
    assert c.get("/watches", headers=H).json()[0]["reached"] is True

    cats = c.get("/categories").json()
    assert any(x["slug"] == "jacket" and x["label"] == "Xhaketa" for x in cats)
    two = c.get("/products?stores=zara,mango&deal=any").json()
    assert two and {p["store"]["slug"] for p in two} <= {"zara", "mango"}

    st = c.put("/device/settings", json={"notify_any_drop": False, "notify_size_back": True,
                                         "only_real": True}, headers=H)
    assert st.status_code == 200
    assert c.delete(f"/watches/{zara['id']}", headers=H).json()["ok"]


def test_sale_start_and_push_settings():
    from app.ingest import maybe_announce_sale
    from app.models import Alert, Device, Store
    c = TestClient(app)
    r = c.post("/device", json={"push_token": "abc", "platform": "ios"}, headers={"X-Device-Id": "sale-dev"})
    assert r.json()["notify_sales"] is True
    with SessionLocal() as db:
        store = db.query(Store).filter_by(slug="zara").one()
        maybe_announce_sale(db, store, 100, datetime(2026, 12, 26))
        assert db.query(Alert).filter_by(device_id="sale-dev", kind="sale_start").count() == 1
        maybe_announce_sale(db, store, 100, datetime(2026, 12, 27))   # not twice in 20 days
        assert db.query(Alert).filter_by(device_id="sale-dev", kind="sale_start").count() == 1
    assert c.get("/products?deal=new_sale").status_code == 200
    assert c.get("/summary").json()["new_sales"] >= 0
    assert c.get("/alerts", headers={"X-Device-Id": "sale-dev"}).json()[0]["product_id"] is None
