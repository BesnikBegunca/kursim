from datetime import datetime, timezone

from sqlalchemy import (
    JSON, LargeBinary, Boolean, DateTime, Float, ForeignKey, Index, Integer, String, Text, UniqueConstraint,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .db import Base


def utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


class Store(Base):
    __tablename__ = "stores"

    id: Mapped[int] = mapped_column(primary_key=True)
    slug: Mapped[str] = mapped_column(String(40), unique=True)
    name: Mapped[str] = mapped_column(String(80))
    website: Mapped[str] = mapped_column(String(255))
    currency: Mapped[str] = mapped_column(String(3), default="EUR")
    enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    last_scraped_at: Mapped[datetime | None] = mapped_column(DateTime)
    sale_announced_at: Mapped[datetime | None] = mapped_column(DateTime)  # last "sale started" push

    products: Mapped[list["Product"]] = relationship(back_populates="store")


class Product(Base):
    __tablename__ = "products"
    __table_args__ = (
        UniqueConstraint("store_id", "external_id", name="uq_store_external"),
        Index("ix_products_category", "category"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    store_id: Mapped[int] = mapped_column(ForeignKey("stores.id"))
    external_id: Mapped[str] = mapped_column(String(80))
    url: Mapped[str] = mapped_column(String(500))
    name: Mapped[str] = mapped_column(String(255))
    category: Mapped[str | None] = mapped_column(String(80))   # normalised: jacket, jeans, ...
    gender: Mapped[str | None] = mapped_column(String(10))     # women / men / kids
    color: Mapped[str | None] = mapped_column(String(60))
    composition: Mapped[str | None] = mapped_column(Text)
    image_url: Mapped[str | None] = mapped_column(String(500))
    sizes_in_stock: Mapped[list | None] = mapped_column(JSON)
    images: Mapped[list | None] = mapped_column(JSON)              # gallery (first = image_url)
    sale_since: Mapped[datetime | None] = mapped_column(DateTime)  # when the store's crossed-out price appeared
    embedding: Mapped[bytes | None] = mapped_column(LargeBinary)   # image embedding (float16) for visual matching

    price: Mapped[float] = mapped_column(Float)                  # what you pay today
    original_price: Mapped[float | None] = mapped_column(Float)  # crossed-out price shown by the store
    currency: Mapped[str] = mapped_column(String(3), default="EUR")

    first_seen: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    last_seen: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    active: Mapped[bool] = mapped_column(Boolean, default=True)

    # Cached deal verdict, refreshed after every scrape (see pricing.py)
    deal_kind: Mapped[str | None] = mapped_column(String(10))  # real | fake | lowest | none | new
    real_discount_pct: Mapped[float | None] = mapped_column(Float)

    store: Mapped[Store] = relationship(back_populates="products")
    snapshots: Mapped[list["PriceSnapshot"]] = relationship(
        back_populates="product", order_by="PriceSnapshot.captured_at", cascade="all, delete-orphan"
    )

    @property
    def shown_discount_pct(self) -> float | None:
        if self.original_price and self.original_price > self.price:
            return round((1 - self.price / self.original_price) * 100, 1)
        return None


class PriceSnapshot(Base):
    """One row per product per day (or whenever the price changes)."""

    __tablename__ = "price_snapshots"
    __table_args__ = (Index("ix_snap_product_time", "product_id", "captured_at"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    product_id: Mapped[int] = mapped_column(ForeignKey("products.id"))
    price: Mapped[float] = mapped_column(Float)
    original_price: Mapped[float | None] = mapped_column(Float)
    captured_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    product: Mapped[Product] = relationship(back_populates="snapshots")


class Device(Base):
    """Anonymous app install. No accounts: the app sends X-Device-Id."""

    __tablename__ = "devices"

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    push_token: Mapped[str | None] = mapped_column(String(300))
    platform: Mapped[str | None] = mapped_column(String(10))       # ios | android
    notify_sales: Mapped[bool] = mapped_column(Boolean, default=True)  # "sale started at Zara" pushes
    notify_any_drop: Mapped[bool] = mapped_column(Boolean, default=True)
    notify_size_back: Mapped[bool] = mapped_column(Boolean, default=True)
    only_real: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)


class Watch(Base):
    __tablename__ = "watches"
    __table_args__ = (UniqueConstraint("device_id", "product_id", name="uq_watch"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    device_id: Mapped[str] = mapped_column(ForeignKey("devices.id"))
    product_id: Mapped[int] = mapped_column(ForeignKey("products.id"))
    target_price: Mapped[float | None] = mapped_column(Float)
    size: Mapped[str | None] = mapped_column(String(10))
    last_notified_price: Mapped[float | None] = mapped_column(Float)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    product: Mapped[Product] = relationship()


class Alert(Base):
    __tablename__ = "alerts"

    id: Mapped[int] = mapped_column(primary_key=True)
    device_id: Mapped[str] = mapped_column(ForeignKey("devices.id"), index=True)
    product_id: Mapped[int | None] = mapped_column(ForeignKey("products.id"), nullable=True)
    kind: Mapped[str] = mapped_column(String(20))  # target | drop | size_back | fake_warning | cheaper_elsewhere
    title: Mapped[str] = mapped_column(String(200))
    body: Mapped[str] = mapped_column(String(500))
    read: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
