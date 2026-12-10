"""Is a discount real? The core of the app.

Rules (window = last 90 days of daily prices):
  * new     – less than `min_history_days` of history: we can't judge yet.
  * fake    – the store shows a crossed-out price, but today's price is not lower than
              what the product usually cost (median of the window before the sale started),
              OR the price was pushed up shortly before the "sale" and that inflated price
              is the one shown as crossed-out.
  * real    – today's price is at least 10 % below the usual (median) price.
  * lowest  – today's price is the lowest of the whole window (and not "real" already).
  * none    – nothing special.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta
from statistics import median

REAL_THRESHOLD = 0.10      # >= 10 % under the usual price
SAME_PRICE_TOLERANCE = 0.03
INFLATION_LOOKBACK_DAYS = 30
INFLATED_MAX_DAYS = 21     # an "original" price that lived < 3 weeks is suspicious


@dataclass
class Point:
    at: datetime
    price: float
    original_price: float | None = None


@dataclass
class Verdict:
    kind: str                       # real | fake | lowest | none | new
    usual_price: float | None       # median before the current price started
    min_price: float | None
    max_price: float | None
    median_price: float | None
    real_discount_pct: float | None  # vs usual price (can be <= 0)
    shown_discount_pct: float | None  # what the store claims
    price_since: datetime | None    # when today's price started
    inflated_from: float | None = None
    inflated_days_before_sale: int | None = None
    reason: str = ""


def _daily(points: list[Point]) -> list[Point]:
    """Keep the last observation per calendar day, sorted."""
    by_day: dict = {}
    for p in sorted(points, key=lambda p: p.at):
        by_day[p.at.date()] = p
    return list(by_day.values())


def evaluate(points: list[Point], *, now: datetime, window_days: int = 90,
             min_history_days: int = 14) -> Verdict:
    pts = [p for p in _daily(points) if p.at >= now - timedelta(days=window_days)]
    if not pts:
        return Verdict("new", None, None, None, None, None, None, None, reason="Pa të dhëna.")

    current = pts[-1]
    price = current.price
    shown = None
    if current.original_price and current.original_price > price:
        shown = round((1 - price / current.original_price) * 100, 1)

    prices = [p.price for p in pts]
    stats = dict(min_price=min(prices), max_price=max(prices), median_price=median(prices))

    # When did today's price start?
    start_idx = len(pts) - 1
    while start_idx > 0 and abs(pts[start_idx - 1].price - price) < 0.005:
        start_idx -= 1
    price_since = pts[start_idx].at
    before = pts[:start_idx]

    span_days = (pts[-1].at - pts[0].at).days
    if span_days < min_history_days or not before:
        return Verdict("new", None, shown_discount_pct=shown, price_since=price_since,
                       real_discount_pct=None, reason="Ende pa histori të mjaftueshme.", **stats)

    # A price that has held for over a month *is* the usual price.
    long_running = (now - price_since).days > 30
    usual = median(prices if long_running else [p.price for p in before])
    real_pct = round((1 - price / usual) * 100, 1)

    # Was the price pushed up shortly before the sale?
    inflated_from = inflated_days = None
    recent = [p for p in before if p.at >= price_since - timedelta(days=INFLATION_LOOKBACK_DAYS)]
    if recent:
        peak = max(p.price for p in recent)
        if peak > usual * (1 + REAL_THRESHOLD):
            peak_days = [p for p in recent if abs(p.price - peak) < 0.005]
            lived = (price_since - peak_days[0].at).days
            if lived <= INFLATED_MAX_DAYS:
                inflated_from, inflated_days = peak, lived

    claims_sale = shown is not None
    if claims_sale and (price >= usual * (1 - SAME_PRICE_TOLERANCE) or inflated_from):
        reason = f"Çmimi i zakonshëm ka qenë €{usual:.2f}."
        if inflated_from:
            reason = (f"Çmimi u ngrit në €{inflated_from:.2f} {inflated_days} ditë para \"zbritjes\". "
                      + reason)
        # An inflated sale that still ends well below usual is not fake, just exaggerated.
        if real_pct >= REAL_THRESHOLD * 100:
            return Verdict("real", usual, real_discount_pct=real_pct, shown_discount_pct=shown,
                           price_since=price_since, inflated_from=inflated_from,
                           inflated_days_before_sale=inflated_days,
                           reason=f"Zbritje reale {real_pct:.0f}%, por dyqani e zmadhon.", **stats)
        return Verdict("fake", usual, real_discount_pct=real_pct, shown_discount_pct=shown,
                       price_since=price_since, inflated_from=inflated_from,
                       inflated_days_before_sale=inflated_days, reason=reason, **stats)

    if real_pct >= REAL_THRESHOLD * 100:
        return Verdict("real", usual, real_discount_pct=real_pct, shown_discount_pct=shown,
                       price_since=price_since,
                       reason=f"{real_pct:.0f}% më lirë se zakonisht (€{usual:.2f}).", **stats)

    if price <= min(p.price for p in before) - 0.005 and span_days >= 30:
        return Verdict("lowest", usual, real_discount_pct=real_pct, shown_discount_pct=shown,
                       price_since=price_since, reason=f"Çmimi më i ulët në {span_days} ditë.", **stats)

    return Verdict("none", usual, real_discount_pct=real_pct, shown_discount_pct=shown,
                   price_since=price_since, reason="Çmim i zakonshëm.", **stats)
