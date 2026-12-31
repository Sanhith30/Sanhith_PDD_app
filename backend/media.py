"""Private storage. Database values are stable references, never temporary URLs."""
from contextlib import contextmanager
from pathlib import Path
import os
import secrets
import tempfile
import time
from urllib.parse import unquote
import jwt
from fastapi import HTTPException
from fastapi.responses import FileResponse, Response
from PIL import Image, UnidentifiedImageError
from auth import SECRET_KEY

ROOT = Path(os.getenv("MEDIA_DIR", "static")).resolve()
BUCKET = os.getenv("PRIVATE_MEDIA_BUCKET") or "clinical-private"
URL = (os.getenv("SUPABASE_URL") or "").rstrip("/")
LEGACY = URL + "/storage/v1/object/public/clinical-images/"
storage = None
IMAGE_FORMATS = ("JPEG", "PNG", "WEBP")
if URL and os.getenv("SUPABASE_KEY"):
    from supabase import create_client
    storage = create_client(URL, os.environ["SUPABASE_KEY"]).storage


@contextmanager
def checked_image(upload):
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "upload"
        with path.open("wb") as output:
            while chunk := upload.file.read(65536):
                if output.tell() + len(chunk) > 12 * 1024 * 1024:
                    raise HTTPException(413, "Image exceeds 12 MB")
                output.write(chunk)
        try:
            with Image.open(path, formats=IMAGE_FORMATS) as image:
                if image.width * image.height > 20000000:
                    raise ValueError
                ext = image.format.lower()
                image.verify()
            with Image.open(path, formats=IMAGE_FORMATS) as image:
                image.load()
        except (UnidentifiedImageError, Image.DecompressionBombError, OSError, ValueError, SyntaxError):
            raise HTTPException(422, "Select a readable JPEG, PNG or WebP image")
        yield path, ext


def save(path, ext, folder):
    key = f"{folder}/{secrets.token_hex(20)}.{ext}"
    if storage:
        try:
            bucket = storage.get_bucket(BUCKET)
            if bucket.public is not False:
                raise HTTPException(503, "Private image storage required")
            storage.from_(BUCKET).upload(key, path.read_bytes(), {"content-type": f"image/{ext}"})
            return "private/" + key
        except Exception:
            raise HTTPException(503, "Private image storage unavailable")
    target = ROOT / key
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(path.read_bytes())
    return "/static/" + key


def link(ref, user):
    if not ref:
        return ""
    if URL and ref.startswith(LEGACY):
        ref = "legacy/" + unquote(ref[len(LEGACY):])
    if not ref.startswith(("/static/", "private/", "legacy/")):
        return ""
    token = jwt.encode({"ref": ref, "uid": user.id, "aud": "media",
                        "exp": int(time.time()) + 3600}, SECRET_KEY, algorithm="HS256")
    return "/static/" + token


def decode(token):
    try:
        return jwt.decode(token, SECRET_KEY, algorithms=["HS256"], audience="media")
    except jwt.PyJWTError:
        raise HTTPException(403, "Image link expired or invalid")


def patient_ref(value, user):
    if not value:
        return ""
    data = decode(value.rsplit("/", 1)[-1])
    if data["uid"] != user.id or "/patient_photos/" not in data["ref"]:
        raise HTTPException(403, "Invalid patient image")
    return data["ref"]


def serve(token):
    ref = decode(token)["ref"]
    headers = {"Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff"}
    if ref.startswith("/static/"):
        path = (ROOT / ref[8:]).resolve()
        if path.is_relative_to(ROOT) and path.is_file():
            return FileResponse(path, headers=headers)
    elif storage:
        kind, key = ref.split("/", 1)
        bucket = BUCKET if kind == "private" else "clinical-images"
        try:
            content = storage.from_(bucket).download(key)
            import mimetypes
            return Response(content, media_type=mimetypes.guess_type(key)[0] or "image/jpeg", headers=headers)
        except Exception:
            raise HTTPException(503, "Image storage unavailable")
    raise HTTPException(404, "Image unavailable")
