from .base import BaseScraper, ScrapedProduct
from .demo import DemoScraper
from .inditex import ItxRestScraper, ZaraScraper
from .jsonld import JsonLdScraper
from .mango import MangoScraper

SCRAPERS: dict[str, type[BaseScraper]] = {
    "demo": DemoScraper,
    "zara": ZaraScraper,
    "itxrest": ItxRestScraper,
    "mango": MangoScraper,
    "jsonld": JsonLdScraper,
}

__all__ = ["SCRAPERS", "BaseScraper", "ScrapedProduct"]
