from fastapi import FastAPI, HTTPException, Request, BackgroundTasks
from urllib.parse import urlsplit
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import Field, StringConstraints, field_validator
from typing import Annotated
import json
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from sqlalchemy.orm import Session
import joblib
import pandas as pd
import numpy as np
import models
from database import engine, get_db
from auth import (verify_password, get_password_hash, get_current_clinician, session_token,
                  security_record, replace_password, limit, keyed_digest)
from fastapi import Depends, UploadFile, File, Form
import logging
import os

import sys
# Force stdout/stderr to be line-buffered so console outputs flush immediately
try:
    sys.stdout.reconfigure(line_buffering=True)
    sys.stderr.reconfigure(line_buffering=True)
except Exception:
    pass

# Ensure temp directory exists
os.makedirs("temp_uploads", exist_ok=True)
from visual_analysis import analyze_lesion_image
import smtplib
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
import time
import secrets
from auth import team_ids
import media

# --- 0. CONFIGURE LOGGING ---
# Move log file to a sub-folder to avoid uvicorn reload loop
log_dir = os.path.join(os.path.dirname(__file__), "logs")
if not os.path.exists(log_dir):
    os.makedirs(log_dir)

log_file = os.path.join(log_dir, "backend_debug.log")
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    handlers=[
        logging.FileHandler(log_file),
        logging.StreamHandler()
    ]
)
logging.getLogger("httpx").setLevel(logging.WARNING)
logger = logging.getLogger("backend")
logger.info("--- BACKEND STARTING UP ---")

# Create tables
models.Base.metadata.create_all(bind=engine)
logging.getLogger("uvicorn.access").disabled = True

app = FastAPI(title="Saveetha Oral Sentry", debug=False, docs_url=None,
              redoc_url=None, openapi_url=None)

origins = [v.strip().rstrip("/") for v in os.getenv(
    "WEB_ORIGINS", "https://sanhith30.github.io,http://127.0.0.1:8080,http://localhost:8080"
).split(",") if v.strip()]
for origin in origins:
    u = urlsplit(origin)
    if (not u.hostname or u.username is not None or u.query or u.fragment or u.path
            or "*" in origin or (u.scheme != "https" and not (
                u.scheme == "http" and u.hostname in {"localhost", "127.0.0.1"}))):
        raise RuntimeError("WEB_ORIGINS must list individual trusted HTTPS or local origins")
class RequestSizeLimit:
    """Enforce actual body size while FastAPI consumes JSON or multipart data."""
    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            return await self.app(scope, receive, send)
        cap = 13 * 1024 * 1024 if scope["path"] in {
            "/predict_full", "/clinicians/profile_photo", "/patients/profile_photo"
        } else 1024 * 1024
        length = dict(scope["headers"]).get(b"content-length", b"0")
        if not length.isdigit() or len(length) > 12 or int(length) > cap:
            error = JSONResponse({"detail": "Request too large."}, status_code=413)
            return await error(scope, receive, send)
        received = 0

        async def limited_receive():
            nonlocal received
            message = await receive()
            received += len(message.get("body", b""))
            if received > cap:
                raise HTTPException(413, "Request too large.")
            return message

        await self.app(scope, limited_receive, send)


app.add_middleware(RequestSizeLimit)
app.add_middleware(
    CORSMiddleware, allow_origins=origins, allow_credentials=False,
    allow_methods=["GET", "POST", "PUT"],
    allow_headers=["Authorization", "Content-Type", "Bypass-Tunnel-Reminder"],
    expose_headers=["Retry-After"],
)


@app.exception_handler(RequestValidationError)
async def invalid_request(request, exc):
    # Never echo submitted passwords, codes or clinical data in error details.
    return JSONResponse({"detail": "Check the required fields and their formats."}, status_code=422)


@app.middleware("http")
async def protect_responses(request: Request, call_next):
    response = await call_next(request)
    response.headers.update({
        "X-Content-Type-Options": "nosniff",
        "Referrer-Policy": "no-referrer",
        "Cache-Control": "private, no-store",
        "Content-Security-Policy": "default-src 'none'; base-uri 'none'; form-action 'none'",
        "Permissions-Policy": "camera=(), microphone=(), geolocation=()",
    })
    if request.url.scheme == "https":
        response.headers["Strict-Transport-Security"] = "max-age=31536000"
    return response


@app.get("/static/{token}")
def get_media(token: str):
    return media.serve(token)


# --- ROOT HEALTH CHECK ---
@app.get("/")
def read_root():
    return {"status": "healthy", "service": "Oral Ulcer AI API"}

# --- 2. SMTP MAIL CONFIGURATION ---
def send_otp_email(receiver_email, otp_code):
    # 1. Try Brevo API first (Recommended: fast, over HTTPS, bypasses SMTP blocks)
    brevo_key = os.environ.get("BREVO_API_KEY")
    if brevo_key and (os.environ.get("SENDER_EMAIL") or os.environ.get("SMTP_USER")):
        try:
            import requests
            url = "https://api.brevo.com/v3/smtp/email"
            headers = {
                "accept": "application/json",
                "api-key": brevo_key,
                "content-type": "application/json"
            }
            sender_email = os.environ.get("SENDER_EMAIL") or os.environ.get("SMTP_USER")
            payload = {
                "sender": {"name": "Saveetha Oral Sentry", "email": sender_email},
                "to": [{"email": receiver_email}],
                "subject": "Saveetha Oral Sentry - Verification Code",
                "htmlContent": f"""
                <html>
                <body>
                    <h3>Saveetha Oral Sentry</h3>
                    <p>Dear Clinician,</p>
                    <p>Your verification code for password reset is: <strong>{otp_code}</strong></p>
                    <p>This code will expire in 10 minutes. If you did not request this reset, please ignore this email.</p>
                    <br>
                    <p>Regards,<br>Saveetha Oral Sentry Team</p>
                </body>
                </html>
                """
            }
            r = requests.post(url, json=payload, headers=headers, timeout=5)
            if r.status_code in [200, 201, 202]:
                logger.info("Email delivery succeeded")
                return True
            else:
                logger.error("Email delivery failed")
        except Exception as e:
            logger.error("Email delivery failed")

    # 2. Try Standard SMTP second (works locally, low timeout to prevent hanging on cloud)
    smtp_host = os.environ.get("SMTP_HOST", "smtp.gmail.com")
    smtp_port = int(os.environ.get("SMTP_PORT", 587))
    smtp_user = os.environ.get("SMTP_USER")
    smtp_pass = os.environ.get("SMTP_PASS")
    if smtp_user and smtp_pass:
        try:
            msg = MIMEMultipart()
            msg['From'] = smtp_user
            msg['To'] = receiver_email
            msg['Subject'] = "Saveetha Oral Sentry - Verification Code"

            body = f"""
            Dear Clinician,

            Your verification code for password reset is: {otp_code}

            This code will expire in 10 minutes. If you did not request this reset, please ignore this email.

            Regards,
            Saveetha Oral Sentry Team
            """
            msg.attach(MIMEText(body, 'plain'))

            server = smtplib.SMTP(smtp_host, smtp_port, timeout=3)
            server.starttls()
            server.login(smtp_user, smtp_pass)
            server.send_message(msg)
            server.quit()
            logger.info("Email delivery succeeded")
            return True
        except Exception as e:
            logger.error("Email delivery failed")

    # 3. Google Apps Script Web App (Third fallback, low timeout)
    script_url = os.environ.get("GMAIL_SCRIPT_URL")
    if script_url and os.getenv("GMAIL_SCRIPT_SECRET"):
        try:
            import requests
            payload = {
                "secret": os.environ.get("GMAIL_SCRIPT_SECRET"),
                "to": receiver_email,
                "subject": "Saveetha Oral Sentry - Verification Code",
                "html": f"""
                <html>
                <body>
                    <h3>Saveetha Oral Sentry</h3>
                    <p>Dear Clinician,</p>
                    <p>Your verification code for password reset is: <strong>{otp_code}</strong></p>
                    <p>This code will expire in 10 minutes. If you did not request this reset, please ignore this email.</p>
                    <br>
                    <p>Regards,<br>Saveetha Oral Sentry Team</p>
                </body>
                </html>
                """
            }

            r = requests.post(script_url, json=payload, timeout=3)
            if r.status_code == 200:
                res_data = r.json()
                if res_data.get("success"):
                    logger.info("Email delivery succeeded")
                    return True
                else:
                    logger.error("Email delivery failed")
            else:
                logger.error("Email delivery failed")
        except Exception as e:
            logger.error("Email delivery failed")

    # 4. Resend API (Fourth fallback, low timeout)
    resend_key = os.environ.get("RESEND_API_KEY")
    if resend_key:
        try:
            import requests
            url = "https://api.resend.com/emails"
            headers = {
                "Authorization": f"Bearer {resend_key}",
                "Content-Type": "application/json"
            }
            sender_email = os.environ.get("SENDER_EMAIL")
            if not sender_email:
                sender_email = "onboarding@resend.dev"

            from_email = f"Saveetha Oral Sentry <{sender_email}>"

            payload = {
                "from": from_email,
                "to": [receiver_email],
                "subject": "Saveetha Oral Sentry - Verification Code",
                "html": f"""
                <p>Dear Clinician,</p>
                <p>Your verification code for password reset is: <strong>{otp_code}</strong></p>
                <p>This code will expire in 10 minutes.</p>
                <br>
                <p>Regards,<br>Saveetha Oral Sentry Team</p>
                """
            }
            r = requests.post(url, json=payload, headers=headers, timeout=3)
            if r.status_code in [200, 201, 202]:
                logger.info("Email delivery succeeded")
                return True
            else:
                logger.error("Email delivery failed")
        except Exception as e:
            logger.error("Email delivery failed")

    return False

# Tests inject small deterministic models without loading production artifacts.
model = image_model = None
if os.getenv("SENTRY_SKIP_MODELS") != "1":
    try:
        # 1. Clinical risk model (logistic regression)
        model = joblib.load("clinical_model.pkl")
        print("Clinical model loaded successfully.")
    except Exception as e:
        print(f"Error loading clinical model: {e}")
        model = None

    try:
        import tensorflow as tf
        # 2. Visual Risk Model (MobileNetV2 .h5)
        # Patch Keras Dense layer deserialization bug in some Keras 3 versions
        try:
            from tensorflow.keras.layers import Dense, Layer
            original_dense_from_config = Dense.from_config
            @classmethod
            def patched_dense_from_config(cls, config):
                config_copy = config.copy()
                config_copy.pop("quantization_config", None)
                return super(Dense, cls).from_config(config_copy)
            Dense.from_config = patched_dense_from_config
            print("Patched Dense.from_config for Keras 3 compatibility.")
        except Exception as patch_err:
            print(f"Could not patch Dense.from_config: {patch_err}")

        image_model = tf.keras.models.load_model("oral_risk_mobilenet_cv_grouped.h5", compile=False)
        print("Image analysis model loaded successfully.")
    except Exception as e:
        print(f"Error loading image model: {e}. Ensure 'oral_risk_mobilenet_cv_grouped.h5' is in the same directory.")
        image_model = None

    # -----------------------------
    # Input Schema (All Features)
    # -----------------------------
class ClinicalInput(BaseModel):
    # Demographics
    age: int
    sex: str
    smoking_status: str
    smoking_duration: int
    smoking_frequency: str
    smokeless_tobacco: int
    alcohol: str
    diabetes: int
    immunocompromised: int
    autoimmune: int
    steroids: int
    chemotherapy: int
    immunosuppressants: int

    # Lesion History
    duration: str
    onset: str
    recurrence: str
    pain: str
    healing_pattern: str

    # Clinical Examination
    site: str
    size_mm: int
    shape: str
    margins: str
    edge: str
    induration: int
    bleeding: int

    # Associated Findings
    lymph_palpable: int
    tender: int
    node_mobility: str
    paraesthesia: int
    weight_loss: int
    fever: int

# -----------------------------
# Granular Risk Calculation
# -----------------------------
def calculate_clinical_red_flag_score(data):
    """
    Calculates a risk percentage (0-100) based on standard clinical red flags.
    This provides 'texture' to the risk score even if the ML model is binary.
    """
    score = 0

    # 1. Chronicity (Duration > 3 weeks is a major indicator)
    if data.get("duration") in ["> 3 weeks", ">3 weeks"]:
        score += 15

    # 2. Tobacco Use
    if data.get("smoking_status") in ["Current", "Past"]:
        score += 10
    if data.get("smokeless_tobacco") == 1:
        score += 10

    # 3. High-Risk Anatomical Site
    site = data.get("site", "")
    if any(keyword in site for keyword in ["Lateral", "Ventral", "Floor", "Tongue"]):
        score += 15

    # 4. Palpation Findings (Induration is high risk)
    if data.get("induration") == 1:
        score += 15

    # 5. Lymph Node Involvement (Fixed nodes are very high risk)
    if data.get("node_mobility") == "Fixed":
        score += 20

    # 6. Edge/Margin Characteristics
    if "Everted" in data.get("edge", ""):
        score += 10
    if data.get("margins") == "Ill-defined":
        score += 10

    # 7. Pain (Painless ulcers are often more suspicious)
    if data.get("pain") == "Painless":
        score += 10

    # 8. Associated Symptoms
    if data.get("paraesthesia") == 1:
        score += 10
    if data.get("weight_loss") == 1:
        score += 10

    return min(score, 100)


# -----------------------------
# Risk Classification Logic
# -----------------------------
def classify_risk(score):
    if score >= 75: # Aligned with typical clinical high-risk thresholds
        return "High", "Biopsy strongly indicated"
    elif score >= 40:
        return "Intermediate", "Close follow-up / biopsy if persists"
    else:
        return "Low", "Conservative management"


# -----------------------------
# Enhanced Explanation Generator
# -----------------------------
def generate_explanation(data):
    explanation = []

    if data.get("duration") in ["> 3 weeks", ">3 weeks"]:
        explanation.append("Duration > 3 weeks")
    if data.get("induration") == 1:
        explanation.append("Induration present on palpation")
    if data.get("margins") == "Ill-defined":
        explanation.append("Ill-defined lesion margins")
    if data.get("node_mobility") == "Fixed":
        explanation.append("Fixed lymph node mobility")
    if data.get("weight_loss") == 1:
        explanation.append("Unexplained weight loss")
    if data.get("smoking_status") in ["Current", "Past"]:
        explanation.append("History of tobacco use")
    if data.get("pain") == "Painless":
        explanation.append("Painless ulcer presentation")
    if "Everted" in data.get("edge", ""):
        explanation.append("Everted lesion edge")
    if data.get("bleeding") == 1:
        explanation.append("Bleeding on touch")
    if data.get("paraesthesia") == 1:
        explanation.append("Paraesthesia or anaesthesia present")

    # Check for High-Risk Sites
    site = data.get("site", "")
    if "Lateral" in site or "Ventral" in site or "Floor" in site:
        explanation.append(f"High-risk anatomical site ({site.replace(' ⚠️', '')})")

    if not explanation:
        explanation.append("No immediate high-risk clinical flags identified.")

    return explanation


# -----------------------------
# Clinical Suggestions
# -----------------------------
def generate_suggestions(category):
    if category == "High":
        return [
            "Oral Squamous Cell Carcinoma",
            "Potentially malignant disorder",
            "Severe epithelial dysplasia"
        ]
    elif category == "Intermediate":
        return [
            "Leukoplakia",
            "Chronic traumatic ulcer",
            "Lichen planus"
        ]
    else:
        return [
            "Aphthous ulcer",
            "Minor traumatic ulcer",
            "Benign mucosal lesion"
        ]


# -----------------------------
# Prediction Endpoint
# -----------------------------
def limit_inference(db: Session = Depends(get_db), user=Depends(get_current_clinician)):
    limit(db, "analysis", str(user.id), 30, 60)


@app.post("/predict", dependencies=[Depends(limit_inference)])
def predict_clinical_risk(input_data: ClinicalInput):
    if model is None:
        logger.error("PREDICT: Model is not loaded!")
        raise HTTPException(status_code=500, detail="ML Model is not loaded on the server.")

    # 1. Convert input to dict safely
    input_dict = input_data.model_dump() if hasattr(input_data, 'model_dump') else input_data.dict()

    # Generate explanations BEFORE translating the text, so the doctor gets the readable version
    explanation = generate_explanation(input_dict)

    # =========================================================
    # 🔥 THE FIX: TRANSLATE FLUTTER TEXT TO STRICT AI MODEL TEXT
    # =========================================================
    # Fix Duration
    if input_dict.get('duration') == "< 2 weeks": input_dict['duration'] = "<2 weeks"
    elif input_dict.get('duration') == "> 3 weeks": input_dict['duration'] = ">3 weeks"

    # Fix Recurrence
    if input_dict.get('recurrence') == "First episode": input_dict['recurrence'] = "First"
    elif input_dict.get('recurrence') == "Recurrent (same site)": input_dict['recurrence'] = "Same site"
    elif input_dict.get('recurrence') == "Recurrent (different sites)": input_dict['recurrence'] = "Different site"

    # Fix Site
    if input_dict.get('site') == "Tongue (Lateral)": input_dict['site'] = "Lateral tongue"
    elif input_dict.get('site') == "Tongue (Ventral)": input_dict['site'] = "Ventral tongue"
    elif input_dict.get('site') == "Buccal Mucosa": input_dict['site'] = "Buccal mucosa"
    elif input_dict.get('site') == "Floor of Mouth": input_dict['site'] = "Floor of mouth"

    # Fix Shape
    if input_dict.get('shape') == "Round/Ovoid": input_dict['shape'] = "Round"

    # Fix Edge
    if input_dict.get('edge') == "Punched out": input_dict['edge'] = "Punched"
    # =========================================================

    # 2. Convert to DataFrame
    input_df = pd.DataFrame([input_dict])

    try:
        # 3. Get probability of Malignancy (Class 1)
        prob = float(model.predict_proba(input_df)[0][1])
        if not 0 <= prob <= 1:
            raise ValueError
    except Exception as e:
        raise HTTPException(status_code=400, detail="Unable to score the clinical inputs")

    # 4. Process Results
    # =========================================================
    # 🔥 HYBRID SCORING: Combine ML Model (40%) + Clinical Flags (60%)
    # =========================================================
    ml_score = prob * 100
    clinical_flag_score = calculate_clinical_red_flag_score(input_dict)

    # Final risk score is a weighted average
    risk_score = round((ml_score * 0.4) + (clinical_flag_score * 0.6), 1)


    category, recommendation = classify_risk(risk_score)
    suggestions = generate_suggestions(category)

    # Calculate confidence based on how much the ML and Flags agree
    agreement = 100 - abs(ml_score - clinical_flag_score)
    confidence = round(max(agreement, 50.0), 1)

    return {
        "success": True,
        "clinicalRiskScore": risk_score,
        "clinicalRiskCategory": category,
        "biopsyRecommendation": recommendation,
        "confidence": f"{confidence}%",
        "riskExplanation": explanation,
        "clinicalSuggestions": suggestions
    }

def owned_case(db, case_id, user):
    case = db.query(models.Case).filter_by(id=case_id, doctor_id=str(user.id)).with_for_update().first()
    if not case:
        raise HTTPException(404, "Case not found")
    return case


@app.post("/predict_full", dependencies=[Depends(limit_inference)])
def predict_full_risk(case_id: int = Form(...), clinical_json: str = Form(...),
                      image: UploadFile = File(...), db: Session = Depends(get_db),
                      current_user: models.Clinician = Depends(get_current_clinician)):
    case = owned_case(db, case_id, current_user)
    patient = db.query(models.Patient).filter(
        models.Patient.patient_id == case.patient_id,
        models.Patient.doctor_id.in_(team_ids(current_user))).first()
    if case.status == "Completed" and case.risk_category != "ERROR":
        raise HTTPException(409, "Case already saved. Open it in history")
    if not patient or not patient.sex.strip() or patient.age <= 0:
        raise HTTPException(422, "Check patient demographics before analysis")
    try:
        fields = ClinicalInput.model_validate_json(clinical_json)
    except ValueError:
        raise HTTPException(422, "Incomplete clinical information")
    if fields.age != patient.age or fields.sex != patient.sex:
        raise HTTPException(409, "Patient details changed. Reload before analysis")
    with media.checked_image(image) as (path, ext):
        clinical = predict_clinical_risk(fields)
        try:
            visual, flags = analyze_lesion_image(str(path), model=image_model)
        except Exception:
            raise HTTPException(503, "Image analysis unavailable. Retry the assessment")
        score = round(0.6 * clinical["clinicalRiskScore"] + 0.4 * visual, 2)
        if score >= 70:
            level, recommendation = "High", "Urgent Biopsy Required"
        elif score >= 35:
            level, recommendation = "Intermediate", "Close Clinical Monitoring / Incisional Biopsy"
        else:
            level, recommendation = "Low", "Topical Management / Review in 2 weeks"
        case.image_path = media.save(path, ext, "uploads")
    case.risk_score = score
    case.clinical_score = clinical["clinicalRiskScore"]
    case.visual_score = visual
    case.risk_category = level + " Risk"
    case.biopsy_recommendation = recommendation
    case.confidence = clinical["confidence"]
    explanations = clinical["riskExplanation"] + flags
    suggestions = generate_suggestions(level)
    case.risk_explanation_json = json.dumps(explanations)
    case.suggestions_json = json.dumps(suggestions)
    # Keep a reproducible snapshot of the exact flattened inputs alongside the original form.
    snapshot = json.loads(case.clinical_json or "{}")
    snapshot["assessment"] = {"inputs": fields.model_dump(), "clinical_model": "clinical_model.pkl",
                              "image_model": "oral_risk_mobilenet_cv_grouped.h5",
                              "scoring_version": "hybrid-1", "mode": "clinical_and_image"}
    case.clinical_json = json.dumps(snapshot)
    case.status = "Completed"
    result = dict(success=True, saved=True, finalRiskScore=score, clinicalRiskScore=case.clinical_score,
                  visualRiskScore=visual, riskCategory=case.risk_category, biopsyRecommendation=recommendation,
                  confidence=case.confidence, riskExplanation=explanations, clinicalSuggestions=suggestions,
                  serverImagePath=media.link(case.image_path, current_user))
    db.commit()
    return result


DisplayName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=160,
                                             pattern=r"^[^\x00-\x1F\x7F<>]+$")]
PatientId = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=80,
                                            pattern=r"^[^/\\?#<>\x00-\x1F\x7F]+$")]
Email = Annotated[str, StringConstraints(strip_whitespace=True, to_lower=True, min_length=3,
                                        max_length=254, pattern=r"^[^\s@<>]+@[^\s@<>]+$")]
Password = Annotated[str, Field(min_length=1, max_length=128)]


class ClinicianCreate(BaseModel):
    name: DisplayName
    email: Email
    password: Password


class ClinicianLogin(BaseModel):
    email: Email
    password: Password


def limit_public(request, db, email, group, maximum, seconds):
    # Rely on the ASGI server's trusted proxy handling, never a client IP header.
    source = request.client.host if request.client else "local"
    limit(db, "source:" + group, source, 120, 60)
    limit(db, "account:" + group, email, maximum, seconds)


def validate_password_strength(password: str):
    if len(password) < 12 or len(password.encode("utf8")) > 72:
        raise HTTPException(400, "Use at least 12 characters and at most 72 bytes")
    if any(c.isspace() for c in password):
        raise HTTPException(status_code=400, detail="Password cannot contain spaces. No spaces are allowed in the password.")
    if not any(c.isalpha() for c in password):
        raise HTTPException(status_code=400, detail="Password must contain at least one letter.")
    if not any(c.isdigit() for c in password):
        raise HTTPException(status_code=400, detail="Password must contain at least one number.")
    if not any(not c.isalnum() for c in password):
        raise HTTPException(status_code=400, detail="Password must contain at least one special character.")

@app.post("/auth/signup")
def signup(clinician: ClinicianCreate, request: Request, db: Session = Depends(get_db)):
    limit_public(request, db, clinician.email, "signup", 6, 600)

    # Validate email format
    import re
    if not re.match(r'^[\w\.\-]+@gmail\.com$', clinician.email.lower()):
        raise HTTPException(status_code=400, detail="Invalid email format. Only @gmail.com email addresses are allowed.")

    validate_password_strength(clinician.password)

    db_user = db.query(models.Clinician).filter(models.Clinician.email == clinician.email.lower()).first()
    if db_user:
        raise HTTPException(status_code=400, detail="Email already registered")

    hashed_password = get_password_hash(clinician.password)

    new_clinician = models.Clinician(name=clinician.name, email=clinician.email.lower(), pass_hash=hashed_password)
    db.add(new_clinician)
    db.commit()
    db.refresh(new_clinician)

    access_token = session_token(db, new_clinician)

    return {
        "success": True,
        "access_token": access_token,
        "user": {"id": new_clinician.id, "name": new_clinician.name, "email": new_clinician.email, "photo_path": media.link(new_clinician.photo_path, new_clinician)}
    }

_DUMMY_HASH = get_password_hash(secrets.token_urlsafe(24))


@app.post("/auth/login")
def login(clinician: ClinicianLogin, request: Request, db: Session = Depends(get_db)):
    limit_public(request, db, clinician.email, "login", 15, 300)
    # Password changes also lock this row. Issue the session for the revision
    # whose password we verified, even when a reset happens concurrently.
    db_user = db.query(models.Clinician).filter_by(email=clinician.email).with_for_update().first()
    valid = verify_password(clinician.password, db_user.pass_hash if db_user else _DUMMY_HASH)
    if not db_user or not valid:
        raise HTTPException(401, "Incorrect email or password.")
    access_token = session_token(db, db_user)
    return {
        "access_token": access_token,
        "user": {"id": db_user.id, "name": db_user.name, "email": db_user.email, "photo_path": media.link(db_user.photo_path, db_user)}
    }

@app.get("/auth/session")
def session_info(current_user: models.Clinician = Depends(get_current_clinician)):
    return {"id": current_user.id, "name": current_user.name, "email": current_user.email,
            "photo_path": media.link(current_user.photo_path, current_user)}


class ResetPasswordRequest(BaseModel):
    email: Email


def deliver_code(email, code):
    if not send_otp_email(email, code):
        logger.error("Password reset delivery failed. Check the email provider.")


@app.post("/auth/reset_password")
def reset_password(req: ResetPasswordRequest, request: Request, tasks: BackgroundTasks,
                   db: Session = Depends(get_db)):
    limit_public(request, db, req.email, "reset", 1, 60)
    limit(db, "reset-hour", req.email, 6, 3600)
    user = db.query(models.Clinician).filter_by(email=req.email).with_for_update().first()
    if user:
        item = security_record(db, user.id)
        code = str(100000 + secrets.randbelow(900000))
        item.reset_digest = keyed_digest("reset:" + req.email, code)
        item.reset_expires = int(time.time()) + 600
        item.attempts = 0
        db.commit()
        tasks.add_task(deliver_code, req.email, code)
    return {"success": True, "message": "If this address is registered, check Gmail for a code."}


class ConfirmResetRequest(ResetPasswordRequest):
    otp: Annotated[str, Field(min_length=1, max_length=32)]
    new_password: Password


@app.post("/auth/confirm_password_reset")
def confirm_password_reset(req: ConfirmResetRequest, request: Request, db: Session = Depends(get_db)):
    limit_public(request, db, req.email, "verify", 15, 600)
    validate_password_strength(req.new_password)
    user = db.query(models.Clinician).filter_by(email=req.email).with_for_update().first()
    item = db.get(models.AccountSecurity, user.id) if user else None
    invalid = HTTPException(400, "Invalid or expired verification code.")
    if not item or not item.reset_digest:
        raise invalid
    if item.reset_expires <= time.time() or not secrets.compare_digest(
            item.reset_digest, keyed_digest("reset:" + req.email, req.otp)):
        item.attempts += 1
        if item.attempts >= 5 or item.reset_expires <= time.time():
            item.reset_digest = item.reset_expires = None
        db.commit()
        raise invalid
    replace_password(db, user, item, req.new_password)
    return {"success": True, "message": "Password updated. Sign in with your new password."}


class ChangePasswordRequest(ResetPasswordRequest):
    old_password: Password
    new_password: Password


@app.post("/auth/change_password")
def change_password(req: ChangePasswordRequest, db: Session = Depends(get_db),
                    current_user: models.Clinician = Depends(get_current_clinician)):
    if current_user.email != req.email:
        raise HTTPException(403, "You can only change your own password.")
    limit(db, "change", str(current_user.id), 10, 600)
    validate_password_strength(req.new_password)
    user = db.query(models.Clinician).filter_by(id=current_user.id).populate_existing().with_for_update().one()
    if not verify_password(req.old_password, user.pass_hash):
        raise HTTPException(401, "Incorrect current password.")
    replace_password(db, user, security_record(db, user.id), req.new_password)
    return {"success": True, "access_token": session_token(db, user)}


@app.post("/clinicians/profile_photo")
async def update_profile_photo(
    photo: UploadFile = File(...),
    db: Session = Depends(get_db),
    current_user: models.Clinician = Depends(get_current_clinician)
):
    db_user = db.query(models.Clinician).filter(models.Clinician.id == current_user.id).first()
    if not db_user:
        raise HTTPException(status_code=404, detail="Clinician not found")

    limit(db, "photo", str(current_user.id), 60, 60)
    with media.checked_image(photo) as (path, ext):
        db_user.photo_path = media.save(path, ext, "profile_photos")
    db.commit()
    return {"success": True, "photo_path": media.link(db_user.photo_path, current_user)}

@app.post("/patients/profile_photo")
async def upload_patient_photo(
    patient_id: str = Form(...),
    photo: UploadFile = File(...),
    db: Session = Depends(get_db),
    current_user: models.Clinician = Depends(get_current_clinician)
):
    limit(db, "photo", str(current_user.id), 60, 60)
    with media.checked_image(photo) as (path, ext):
        ref = media.save(path, ext, "patient_photos")
    return {"success": True, "photo_path": media.link(ref, current_user)}

class IdentifiedPatient(BaseModel):
    patient_id: PatientId

    @field_validator("patient_id")
    @classmethod
    def valid_id(cls, value):
        if value in {".", ".."}:
            raise ValueError("Invalid patient ID")
        return value

class RecordInput(IdentifiedPatient):
    clinical_json: str = Field(default="{}", max_length=262144)

    @field_validator("clinical_json")
    @classmethod
    def valid_record(cls, value):
        try:
            if not isinstance(json.loads(value), dict):
                raise ValueError
        except (ValueError, RecursionError):
            raise ValueError("Invalid clinical record")
        return value


class PatientCreate(RecordInput):
    name: DisplayName
    age: int = Field(gt=0, le=130)
    sex: DisplayName
    photo_path: str = ""
    doctor_id: str
    last_updated: int

@app.post("/patients")
def create_patient(patient: PatientCreate, db: Session = Depends(get_db), current_user: models.Clinician = Depends(get_current_clinician)):
    db_patient = db.query(models.Patient).filter(
        models.Patient.patient_id == patient.patient_id
    ).with_for_update().first()

    if not db_patient and db.query(models.Case).filter_by(patient_id=patient.patient_id).first():
        raise HTTPException(409, "Patient ID unavailable")
    if db_patient and db_patient.doctor_id not in team_ids(current_user):
        raise HTTPException(409, "Patient ID unavailable")
    patient.doctor_id = str(current_user.id)
    if patient.photo_path:
        patient.photo_path = media.patient_ref(patient.photo_path, current_user)
    elif db_patient:
        patient.photo_path = db_patient.photo_path
    if db_patient:
        db_patient.name = patient.name
        db_patient.age = patient.age
        db_patient.sex = patient.sex
        db_patient.photo_path = patient.photo_path
        db_patient.clinical_json = patient.clinical_json
        db_patient.last_updated = patient.last_updated

    else:
        new_patient = models.Patient(**patient.model_dump())
        db.add(new_patient)
    db.commit()
    return {"success": True}

@app.get("/patients/{patient_id}")
def get_patient(patient_id: str, db: Session = Depends(get_db), current_user: models.Clinician = Depends(get_current_clinician)):
    patient = db.query(models.Patient).filter(
        models.Patient.patient_id == patient_id, models.Patient.doctor_id.in_(team_ids(current_user))).first()
    if patient:
        return {**{col.name: getattr(patient, col.name) for col in patient.__table__.columns},
                "photo_path": media.link(patient.photo_path, current_user)}
    return None

class CaseCreate(RecordInput):
    patient_name: DisplayName
    doctor_id: str
    created_at: int

class CaseUpdate(BaseModel):
    image_path: str
    risk_score: float
    clinical_score: float = 0.0
    visual_score: float = 0.0
    risk_category: str
    biopsy_recommendation: str
    confidence: str
    risk_explanation_json: str
    suggestions_json: str

@app.post("/cases")
def create_case(case: CaseCreate, db: Session = Depends(get_db), current_user: models.Clinician = Depends(get_current_clinician)):
    patient = db.query(models.Patient).filter(
        models.Patient.patient_id == case.patient_id, models.Patient.doctor_id.in_(team_ids(current_user))).with_for_update().first()
    if not patient:
        raise HTTPException(404, "Patient not found")
    case.doctor_id = str(current_user.id)
    case.patient_name = patient.name
    new_case = models.Case(**case.model_dump())
    new_case.status = "Pending Image Analysis"
    db.add(new_case)
    db.commit()
    db.refresh(new_case)
    return {"id": new_case.id}

@app.put("/cases/{case_id}/complete")
def complete_case(case_id: int, case_update: CaseUpdate, db: Session = Depends(get_db), current_user: models.Clinician = Depends(get_current_clinician)):
    # Older clients still acknowledge completion. Never accept scores from a client.
    case = owned_case(db, case_id, current_user)
    if case.status != "Completed":
        raise HTTPException(409, "Analysis has not completed")
    return {"success": True}

@app.get("/cases/{case_id}")
def get_case(case_id: int, db: Session = Depends(get_db), current_user: models.Clinician = Depends(get_current_clinician)):
    from sqlalchemy import cast, String
    result = db.query(models.Case, models.Clinician.name, models.Patient.photo_path).outerjoin(
        models.Clinician, models.Case.doctor_id == cast(models.Clinician.id, String)
    ).outerjoin(
        models.Patient, (models.Case.patient_id == models.Patient.patient_id) &
        models.Patient.doctor_id.in_(team_ids(current_user))
    ).filter(models.Case.id == case_id, models.Case.doctor_id.in_(team_ids(current_user))).first()

    if not result:
        return None

    case_data = result[0].__dict__.copy()
    case_data.pop('_sa_instance_state', None)
    case_data['doctor_name'] = result[1]
    case_data['patient_photo'] = media.link(result[2], current_user)
    case_data['image_path'] = media.link(case_data['image_path'], current_user)
    return case_data

@app.get("/cases")
def get_cases(completed: bool = False, db: Session = Depends(get_db), current_user: models.Clinician = Depends(get_current_clinician)):
    # Latest assessment per patient within the authorized department.
    from sqlalchemy import func

    subq = db.query(
        models.Case.patient_id,
        func.max(models.Case.id).label('max_id')
    ).filter(models.Case.doctor_id.in_(team_ids(current_user)))
    if completed:
        subq = subq.filter(models.Case.status == "Completed", models.Case.risk_category.in_(
            ["Low Risk", "Intermediate Risk", "High Risk", "Low", "Intermediate", "High"]))
    subq = subq.group_by(models.Case.patient_id).subquery()

    from sqlalchemy import cast, String
    results = db.query(models.Case, models.Clinician.name, models.Patient.photo_path, models.Patient.age, models.Patient.sex).join(
        subq, models.Case.id == subq.c.max_id
    ).outerjoin(
        models.Clinician, models.Case.doctor_id == cast(models.Clinician.id, String)
    ).outerjoin(
        models.Patient, (models.Case.patient_id == models.Patient.patient_id) &
        models.Patient.doctor_id.in_(team_ids(current_user))
    ).order_by(models.Case.created_at.desc()).all()

    final_list = []
    for r in results:
        c_dict = r[0].__dict__.copy()
        c_dict.pop('_sa_instance_state', None)
        c_dict['doctor_name'] = r[1]
        c_dict['patient_photo'] = media.link(r[2], current_user)
        c_dict['image_path'] = media.link(c_dict['image_path'], current_user)
        c_dict['patient_age'] = r[3]
        c_dict['patient_sex'] = r[4]
        final_list.append(c_dict)
    return final_list

@app.get("/patients/{patient_id}/history")
def get_patient_history(patient_id: str, db: Session = Depends(get_db), current_user: models.Clinician = Depends(get_current_clinician)):
    """
    Return only visits owned by this clinician or their configured team.
    Includes the doctor's name and patient's photo for each assessment.
    """
    from sqlalchemy import cast, String
    results = db.query(models.Case, models.Clinician.name, models.Patient.photo_path).outerjoin(
        models.Clinician, models.Case.doctor_id == cast(models.Clinician.id, String)
    ).outerjoin(
        models.Patient, (models.Case.patient_id == models.Patient.patient_id) &
        models.Patient.doctor_id.in_(team_ids(current_user))
    ).filter(
        models.Case.patient_id == patient_id,
        models.Case.doctor_id.in_(team_ids(current_user))
    ).order_by(models.Case.created_at.asc()).all()

    final_list = []
    for r in results:
        c_dict = r[0].__dict__.copy()
        c_dict.pop('_sa_instance_state', None)
        c_dict['doctor_name'] = r[1]
        c_dict['patient_photo'] = media.link(r[2], current_user)
        c_dict['image_path'] = media.link(c_dict['image_path'], current_user)
        final_list.append(c_dict)
    return final_list

class CasePatientDetailsUpdate(IdentifiedPatient):
    patient_name: DisplayName

@app.put("/cases/{case_id}/details")
def update_case_patient_details(case_id: int, update_data: CasePatientDetailsUpdate, db: Session = Depends(get_db), current_user: models.Clinician = Depends(get_current_clinician)):
    case = owned_case(db, case_id, current_user)
    old = case.patient_id
    patient = db.query(models.Patient).filter_by(patient_id=old).with_for_update().first()
    if not patient or patient.doctor_id not in team_ids(current_user):
        raise HTTPException(404, "Patient not found")
    new = update_data.patient_id.strip()
    name = update_data.patient_name.strip()
    if not new or not name:
        raise HTTPException(422, "Patient ID and name required")
    if old != new and (db.get(models.Patient, new) or db.query(models.Case).filter_by(patient_id=new).first()):
        raise HTTPException(409, "Patient ID unavailable")
    visits = db.query(models.Case).filter_by(patient_id=old)
    if visits.filter(~models.Case.doctor_id.in_(team_ids(current_user))).first():
        raise HTTPException(409, "Record spans multiple teams")
    visits.update({"patient_id": new, "patient_name": name}, synchronize_session=False)
    patient.patient_id, patient.name = new, name
    db.commit()
    return {"success": True}

# Entry point for local testing
if __name__ == '__main__':
    import uvicorn
    uvicorn.run(app, host='0.0.0.0', port=int(os.getenv('PORT', '5000')), reload=False, access_log=False)
