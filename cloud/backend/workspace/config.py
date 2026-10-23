import os
from dataclasses import dataclass
from pathlib import Path

from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parents[1] / ".env", override=False)


@dataclass
class Settings:
    database_url: str = os.getenv("DATABASE_URL", "sqlite:///./workspace.db")
    environment: str = os.getenv("APP_ENV", "local")
    secure_cookies: bool = os.getenv("SESSION_SECURE_COOKIE", "false") == "true"
    storage_path: str = os.getenv("STORAGE_PATH", "./private")
    storage_key: str = os.getenv("STORAGE_KEY", "")
    billing_secret: str = os.getenv("BILLING_WEBHOOK_SECRET", "")
    stripe_secret: str = os.getenv("STRIPE_SECRET", "")
    stripe_webhook_secret: str = os.getenv("STRIPE_WEBHOOK_SECRET", "")
    stripe_price: str = os.getenv("STRIPE_PRICE_ID", "")
    web_url: str = os.getenv("WEB_URL", "http://127.0.0.1:5173")
    ai_enabled: bool = os.getenv("AI_ENABLED", "false") == "true"
    ai_policy_approved: bool = os.getenv("AI_POLICY_APPROVED", "false") == "true"
    ai_base_url: str = os.getenv("AI_BASE_URL", "")
    ai_key: str = os.getenv("AI_API_KEY", "")
    ai_model: str = os.getenv("AI_MODEL", "")
    ai_monthly_limit: int = int(os.getenv("AI_MONTHLY_LIMIT", "100"))

    def validate(self):
        if self.environment == "production":
            if not self.secure_cookies or not self.web_url.startswith("https://"):
                raise RuntimeError("Production requires HTTPS and secure cookies.")
            if not self.database_url.startswith("postgresql") or not self.storage_key:
                raise RuntimeError("Production requires PostgreSQL and a storage encryption key.")
