from .base import BaseScraper, ScrapedProduct
from .demo import DemoScraper
from .inditex import ItxRestScraper, ZaraScraper
from .jsonld import JsonLdScraper

SCRAPERS: dict[str, type[BaseScraper]] = {
    "demo": DemoScraper,
    "zara": ZaraScraper,
    "itxrest": ItxRestScraper,
    "jsonld": JsonLdScraper,
}

__all__ = ["SCRAPERS", "BaseScraper", "ScrapedProduct"]
