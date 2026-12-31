from sqlalchemy import create_engine
from sqlalchemy.orm import declarative_base, sessionmaker
from sqlalchemy.engine import make_url
import os

from pathlib import Path
from dotenv import load_dotenv

if os.getenv("SENTRY_LOAD_ENV", "1") == "1":
    load_dotenv(Path(__file__).with_name(".env"), override=False, interpolate=False)

SQLALCHEMY_DATABASE_URL = make_url(os.environ["DATABASE_URL"])
if SQLALCHEMY_DATABASE_URL.get_backend_name() == "postgresql":
    if SQLALCHEMY_DATABASE_URL.host not in (None, "localhost", "127.0.0.1", "::1"):
        if SQLALCHEMY_DATABASE_URL.query.get("sslmode") not in {"verify-ca", "verify-full", "require"}:
            SQLALCHEMY_DATABASE_URL = SQLALCHEMY_DATABASE_URL.update_query_dict({"sslmode": "require"})

engine = create_engine(SQLALCHEMY_DATABASE_URL, hide_parameters=True, pool_pre_ping=True)
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
Base = declarative_base()

def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


