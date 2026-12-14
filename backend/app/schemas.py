from datetime import date, datetime

from pydantic import BaseModel, ConfigDict


class StoreOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    slug: str
    name: str
    website: str
    last_scraped_at: datetime | None = None


class ProductCard(BaseModel):
    id: int
    store: StoreOut
    name: str
    url: str
    image_url: str | None
    price: float
    original_price: float | None
    currency: str
    shown_discount_pct: float | None
    deal_kind: str | None
    real_discount_pct: float | None
    sizes_in_stock: list[str] | None
    color: str | None
    watched: bool = False


class VerdictOut(BaseModel):
    kind: str
    reason: str
    usual_price: float | None
    min_price: float | None
    max_price: float | None
    median_price: float | None
    inflated_from: float | None
    inflated_days_before_sale: int | None
    price_since: datetime | None


class Alternative(BaseModel):
    product: ProductCard
    score: int
    difference: float  # alternative price - this price (negative = cheaper)


class ProductDetail(ProductCard):
    images: list[str] = []
    sale_since: datetime | None = None
    composition: str | None
    category: str | None
    last_seen: datetime
    verdict: VerdictOut
    best_alternative: Alternative | None


class PricePoint(BaseModel):
    date: date
    price: float
    original_price: float | None


class CompareOut(BaseModel):
    product: ProductCard
    alternatives: list[Alternative]


class CategoryOut(BaseModel):
    slug: str
    label: str
    count: int


class Summary(BaseModel):
    products: int
    with_discount: int
    real: int
    fake: int
    stores: int
    new_sales: int = 0


class DeviceIn(BaseModel):
    push_token: str | None = None
    platform: str | None = None  # ios | android


class SettingsIO(BaseModel):
    notify_any_drop: bool
    notify_size_back: bool
    only_real: bool
    notify_sales: bool = True


class WatchIn(BaseModel):
    product_id: int
    target_price: float | None = None
    size: str | None = None


class WatchOut(BaseModel):
    id: int
    product: ProductCard
    target_price: float | None
    size: str | None
    reached: bool


class LiveSize(BaseModel):
    name: str | None
    in_stock: bool
    soon: bool = False


class LiveOut(BaseModel):
    supported: bool
    sizes: list[LiveSize] = []


class AlertOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    product_id: int | None
    kind: str
    title: str
    body: str
    read: bool
    created_at: datetime
