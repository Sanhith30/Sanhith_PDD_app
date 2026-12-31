"""Explicitly migrate referenced local files to the configured private bucket."""
from pathlib import Path
from PIL import Image
from database import SessionLocal
from models import Clinician, Patient, Case
import media


def migrate():
    if not media.storage:
        raise RuntimeError("Configure private storage before migration")
    with SessionLocal() as db:
        for model, field, folder in [(Clinician, "photo_path", "profile_photos"),
                                     (Patient, "photo_path", "patient_photos"),
                                     (Case, "image_path", "uploads")]:
            for row in db.query(model):
                ref = getattr(row, field)
                if not ref or not ref.startswith("/static/"):
                    continue
                path = (media.ROOT / ref[8:]).resolve()
                if not path.is_relative_to(media.ROOT) or not path.is_file():
                    continue
                with Image.open(path) as image:
                    ext = image.format.lower()
                    image.verify()
                setattr(row, field, media.save(path, ext, folder))
        db.commit()


if __name__ == "__main__":
    migrate()
