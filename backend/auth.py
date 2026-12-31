import jwt
import os
import secrets
import logging
import hmac
import time
from datetime import datetime, timedelta, timezone
import bcrypt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlalchemy.orm import Session
from database import get_db
import models

SECRET_KEY = os.environ.get("JWT_SECRET_KEY")
if not SECRET_KEY and (os.getenv("APP_ENV") == "production" or os.getenv("SPACE_ID")):
    raise RuntimeError("Set JWT_SECRET_KEY in the deployment secrets before starting")
if not SECRET_KEY:
    logging.getLogger(__name__).warning("Temporary signing key. Sessions end when the process restarts.")
    SECRET_KEY = secrets.token_urlsafe(48)
if len(SECRET_KEY.strip()) < 32 or SECRET_KEY.startswith(("replace-", "change-me")):
    raise RuntimeError("JWT_SECRET_KEY must contain at least 32 characters")


def team_ids(user):
    """Only explicitly enrolled clinician IDs share the department caseload."""
    members = {v.strip() for v in os.getenv("CLINICIAN_TEAM_IDS", "").split(",") if v.strip()}
    return members if str(user.id) in members else {str(user.id)}

ALGORITHM = "HS256"
ACCESS_TOKEN_EXPIRE_DAYS = 30

security = HTTPBearer()

def verify_password(plain_password: str, hashed_password: str) -> bool:
    try:
        return bcrypt.checkpw(plain_password.encode('utf-8'), hashed_password.encode('utf-8'))
    except ValueError:
        return False

def get_password_hash(password: str) -> str:
    salt = bcrypt.gensalt(rounds=12)
    return bcrypt.hashpw(password.encode('utf-8'), salt).decode('utf-8')

def create_access_token(data: dict):
    to_encode = data.copy()
    expire = datetime.now(timezone.utc) + timedelta(days=ACCESS_TOKEN_EXPIRE_DAYS)
    to_encode.update({"exp": expire})
    return jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)

def get_current_clinician(credentials: HTTPAuthorizationCredentials = Depends(security), db: Session = Depends(get_db)):
    token = credentials.credentials
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM], options={"require": ["exp", "sub"]})
        email: str = payload.get("sub")
        if email is None:
            raise HTTPException(status_code=401, detail="Invalid token")
    except jwt.PyJWTError:
        raise HTTPException(status_code=401, detail="Could not validate credentials")
    
    clinician = db.query(models.Clinician).filter(models.Clinician.email == email).first()
    if clinician is None:
        raise HTTPException(status_code=401, detail="User not found")
    if payload.get("revision", 0) != revision(db, clinician.id):
        raise HTTPException(401, "Session expired. Sign in again.")
    return clinician

def revision(db, clinician_id):
    return db.query(models.AccountSecurity.revision).filter_by(clinician_id=clinician_id).scalar() or 0


def session_token(db, clinician):
    return create_access_token({"sub": clinician.email, "revision": revision(db, clinician.id)})


def security_record(db, clinician_id):
    # Call only with the clinician row locked. The password and revision must
    # change in the same transaction, including for pre-existing accounts.
    item = db.get(models.AccountSecurity, clinician_id)
    if item is None:
        item = models.AccountSecurity(clinician_id=clinician_id, revision=0, attempts=0)
        db.add(item)
    return item


def replace_password(db, clinician, record, password):
    for old in (clinician.pass_hash, record.previous, record.earlier):
        if old and verify_password(password, old):
            raise HTTPException(400, "Choose a password different from the last three.")
    record.earlier, record.previous = record.previous, clinician.pass_hash
    clinician.pass_hash = get_password_hash(password)
    record.revision += 1
    record.reset_digest = record.reset_expires = None
    record.attempts = 0
    db.commit()


def keyed_digest(purpose, value):
    return hmac.digest(SECRET_KEY.encode(), (purpose + ":" + value).encode(), "sha256").hex()


def limit(db, scope, identity, maximum, seconds):
    """Atomic, database-backed windows shared by API workers. Run before writes."""
    from sqlalchemy import case, delete
    if db.get_bind().dialect.name == "sqlite":
        from sqlalchemy.dialects.sqlite import insert
    else:
        from sqlalchemy.dialects.postgresql import insert
    table = models.RequestLimit
    now = int(time.time())
    key = keyed_digest("quota:" + scope, identity)
    if secrets.randbelow(128) == 0:
        db.execute(delete(table).where(table.expires <= now))
    reset = table.expires <= now
    stmt = insert(table).values(scope=key, hits=1, expires=now + seconds)
    stmt = stmt.on_conflict_do_update(
        index_elements=[table.scope],
        set_={"hits": case((reset, 1), else_=table.hits + 1),
              "expires": case((reset, now + seconds), else_=table.expires)},
    ).returning(table.hits, table.expires)
    hits, expires = db.execute(stmt).one()
    db.commit()
    if hits > maximum:
        raise HTTPException(429, "Too many requests. Please try again later.",
                            headers={"Retry-After": str(max(1, expires - now))})
