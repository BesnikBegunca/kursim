from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    # Railway gives DATABASE_URL for Postgres; locally SQLite is enough.
    database_url: str = "sqlite:///./kursim.db"

    # Which stores to scrape and how (see stores.yaml).
    stores_file: Path = Path(__file__).resolve().parent.parent / "stores.yaml"

    # Run the scraper inside the web process every N hours (0 = off; use the CLI/cron instead).
    scrape_every_hours: int = 0

    # How many stores are scraped at the same time (each store keeps its own polite pace).
    scrape_workers: int = 4

    # Politeness: pause between requests to the same store, in seconds.
    request_delay_seconds: float = 1.5
    user_agent: str = "KursimBot/0.1 (+price comparison; contact: you@example.com)"

    # Deal logic
    history_window_days: int = 90
    min_history_days: int = 14

    # Push notifications (optional). Path to a Firebase service-account JSON.
    firebase_credentials: str | None = None

    @property
    def sqlalchemy_url(self) -> str:
        url = self.database_url
        # Railway/Heroku style URLs -> psycopg3 driver
        if url.startswith("postgres://"):
            url = "postgresql+psycopg://" + url[len("postgres://"):]
        elif url.startswith("postgresql://"):
            url = "postgresql+psycopg://" + url[len("postgresql://"):]
        return url


settings = Settings()
