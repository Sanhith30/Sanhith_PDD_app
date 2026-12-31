# <p align="center">Saveetha Oral Sentry (Oral Ulcer AI)</p>

<p align="center">
  <strong>A Hybrid Decision Support Research Prototype for Oral Lesion Screening and Risk Stratification</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/FastAPI-005571?style=for-the-badge&logo=fastapi&logoColor=white" alt="FastAPI">
  <img src="https://img.shields.io/badge/TensorFlow-FF6F00?style=for-the-badge&logo=tensorflow&logoColor=white" alt="TensorFlow">
  <img src="https://img.shields.io/badge/PostgreSQL-4169E1?style=for-the-badge&logo=postgresql&logoColor=white" alt="PostgreSQL">
  <img src="https://img.shields.io/badge/OpenCV-5C3EE8?style=for-the-badge&logo=opencv&logoColor=white" alt="OpenCV">
  <img src="https://img.shields.io/badge/IBM_SPSS-00599C?style=for-the-badge&logo=ibm&logoColor=white" alt="IBM SPSS">
</p>

<p align="center">
  <a href="#key-features">Key Features</a> •
  <a href="#app-interface-and-demo">App Demo</a> •
  <a href="#system-architecture">System Architecture</a> •
  <a href="#hybrid-ai-inference-engine">Hybrid AI Deep Dive</a> •
  <a href="#platform-comparison">Platform comparison</a> •
  <a href="#installation-and-setup">Setup Guide</a>
</p>

---

## 🚀 Live Cloud Deployment

* **Live Web Application:** [Sanhith_PDD_app Web Client](https://Sanhith30.github.io/Sanhith_PDD_app/)
* **Live Production API:** `https://sanhith30-oral-ulcer-ai-backend.hf.space`
* **Cloud Database & Storage:** Supabase Cloud (`aws-1-ap-south-1`)
* **Email Delivery API:** Google Apps Script Web App (Gmail Relay)

---

## Project Overview

Saveetha Oral Sentry is an advanced mobile-web clinical decision support application designed to assist dental professionals and clinicians in the early screening, risk stratification, and monitoring of oral ulcers and potentially malignant oral disorders (OPMDs).

The screening workflow combines a clinical form with a photograph. The risk score is a research output. Clinical accuracy, class mapping and decision thresholds still require independent validation. No patient outcome study is included.

## Key Features

* **Clinician sign-in** uses tokens and supports password reset by email through the configured provider.
* **Premium "Surgical Luxury" UI**: Built with a dark maroon and gold aesthetic specifically designed for clinical and hospital environments.
* **Patient Case Management**: Complete profile management with authenticated sessions, allowing doctors to review patient history and visit logs.
* **Explainable Hybrid AI**: Risk scores calculated dynamically by fusing visual predictions (Deep Learning) and patient diagnostic variables (Machine Learning) using red-flag rules.
* **Computer Vision Processing**: OpenCV heuristics run locally to isolate and check for lesion color intensity (Erythema), margins, and borders.
* **Visual Analytics**: Interactive fl_charts detailing patient risk distributions over time.
* **Automated Referral Reports**: Generates formal clinical PDF reports ready for printing or routing to referral centers.

---

## App Interface and Demo

> **Watch the Full Video Demo Here:** [YouTube Shorts Demo](https://youtube.com/shorts/pcS3mV_aGtM)

| Splash Screen | Dashboard | AI Result & Risk Analysis |
|:---:|:---:|:---:|
| <img src="frontend/docs/images/Screenshot_20260514-151801.png" width="230"> | <img src="frontend/docs/images/Screenshot_20260514-151709.png" width="230"> | <img src="frontend/docs/images/Screenshot_20260514-151745.png" width="230"> |

---

## Clinical Workflow & User Guide

Saveetha Oral Sentry facilitates a seamless, end-to-end diagnostic workflow designed specifically for hospital dental departments:

1. **Clinician Authentication**: Clinicians register with their name, email, and password. Access token security is enforced using PyJWT.
2. **Onboarding Visual Tour**: Newly registered clinicians are greeted with an interactive visual tour highlighting the app's features and core layout.
3. **Patient Search & Intake**: Input a unique Patient ID (e.g., `PT001`). If the patient exists in the central PostgreSQL database, the app automatically pulls and displays their historical records and clinical data. If the patient is new, the clinician registers them with basic demographics (name, age, sex, and profile photo).
4. **Clinical Examination & History Entry**:
   * **Step A (Demographics)**: Records smoking habits (status, duration, daily frequency), smokeless tobacco usage, alcohol habits, and general medical conditions (diabetes, chemotherapy, steroids).
   * **Step B (Lesion History)**: Records duration, onset type, recurrence pattern, healing progress, and pain intensity.
   * **Step C (Physical Examination)**: Records anatomical lesion site, dimensions (in mm), shape, margins, edge type, induration, and bleeding on touch.
   * **Step D (Associated Findings)**: Records lymph node palpation (tenderness, mobility), weight loss, fever, or paraesthesia.
5. **Ulcer Photography**: Using the device's native camera, the clinician takes a clear photo of the oral ulcer.
6. **Multi-Modal AI Risk Assessment**: Pressing "Process AI Analysis" securely uploads the raw clinical JSON and photograph to the FastAPI backend.
7. **Diagnostics Breakdown & Report Sharing**: The clinician receives an instant combined risk rating (Low, Intermediate, High) with recommendations and a clinical agreement indicator. They can generate and print a formal clinical PDF referral report with signature blocks for department head sign-off.

---

## System Architecture

The deployment configuration connects the following components.

```mermaid
graph TD
    subgraph Frontend [Mobile/Web Client - Flutter]
        UI[Surgical Luxury UI]
    end
    
    subgraph CloudBackend [FastAPI Server - Hugging Face Spaces]
        API[REST API Endpoints]
        Auth[PyJWT Authentication]
        AIEngine[Hybrid AI Inference Engine]
    end
    
    subgraph SupabaseCloud [Database & Storage - Supabase]
        DB[(PostgreSQL Database)]
        Storage[(Private Storage)]
    end
    
    subgraph EmailService [Google Apps Script API]
        GAS[Gmail Relay Web App]
    end
    
    UI <-->|HTTP/HTTPS| API
    API <--> Auth
    API <--> DB
    API -->|Persist Photos| Storage
    API -->|Trigger OTP| GAS
    GAS -->|SMTP delivery| UI
```

### 1. Frontend Client (Flutter Mobile & Web)
A high-performance, cross-platform client that compiles natively to Android/iOS and Web. It features interactive dashboard analytics, dynamic API host switching, direct image capture/upload, and automated clinical PDF report generation.

### 2. Cloud Backend API (FastAPI & Hugging Face Spaces)
The Docker configuration serves FastAPI on Hugging Face Spaces. The backend authenticates clinicians, runs clinical scoring, then processes the photograph.

### 3. Cloud Database & Storage (Supabase)
* **PostgreSQL:** Managed database storing clinician profiles, patient records, and case files.
* **Supabase Storage** uses a private bucket for new uploads. The server issues temporary image links after checking access. Without a storage client, local media lives under the backend static directory. Persist that directory outside ephemeral containers.

### 4. Email delivery

Password reset tries the configured email providers. For Brevo, set `BREVO_API_KEY` and a verified `SENDER_EMAIL`. Codes expire after ten minutes or five incorrect attempts. The database stores only a keyed digest of each active code and shares attempt limits across workers.

## Database Schema & Relations

The PostgreSQL database contains tables managed dynamically via SQLAlchemy ORM on backend server startup. The tables are structured as follows:

```mermaid
erDiagram
    CLINICIANS {
        integer id PK
        string name
        string email UK
        string pass_hash
        string photo_path
    }
    PATIENTS {
        string patient_id PK
        string name
        integer age
        string sex
        string photo_path
        text clinical_json
        string doctor_id
        bigint last_updated
    }
    CASES {
        integer id PK
        string patient_id
        string patient_name
        string doctor_id
        bigint created_at
        string image_path
        text clinical_json
        float risk_score
        float clinical_score
        float visual_score
        string risk_category
        string biopsy_recommendation
        string confidence
        text risk_explanation_json
        text suggestions_json
        string status
    }
    APP_SETTINGS {
        string key PK
        string value
    }
    
    CLINICIANS ||--o{ PATIENTS : "registers"
    CLINICIANS ||--o{ CASES : "assesses"
    PATIENTS ||--o{ CASES : "has"
```

### Database Tables Breakdown
* **`clinicians` Table**: Stores the credential records of registered dental professionals. Hashed credentials (`pass_hash` using bcrypt) are used for authentication.
* **`patients` Table**: Houses persistent profiles of clinical patients. `clinical_json` stores structured demographics and history states that auto-populate on lookup.
* **`cases` Table**: Captures individual diagnostic records. Each case stores the final fused AI scores, biopsy guidelines, clinical agreement indicators, risk explanation bullets (`risk_explanation_json`), and differential diagnosis suggestions (`suggestions_json`).
* **`app_settings` Table**: Stores internal application configurations and global metadata variables.

---

## Hybrid AI Inference Engine

The tabular pipeline in `clinical_model.pkl` uses scaling, categorical encoding and logistic regression. The server computes a capped clinical rule score and rounds the clinical blend to one decimal. The active image checkpoint is `oral_risk_mobilenet_cv_grouped.h5`. OpenCV provides whole-frame observations and never replaces failed model inference.

```text
clinical = round(0.40 * tabular + 0.60 * rules, 1)
final = round(0.60 * clinical + 0.40 * visual, 2)
clinical agreement = max(50, 100 - abs(tabular - rules))
```

The effective contributions before rounding are 24% tabular, 36% rules and 40% visual. The API retains the field name `confidence` for compatibility. It measures agreement between the two clinical components and excludes the image. The full assessment uses 35 and 70 as the intermediate and high cutoffs. Clinical-only analysis retains 40 and 75. Suggestions follow the returned category. The server commits completed assessments and retains the inputs used. Cases with missing demographics, invalid images or failed inference require a retry.

## Platform comparison

The supplied CSV contains 25 simulated observations per platform. Reproduce the values with `python frontend/compare_platforms.py` and SciPy. These are unadjusted two-sided independent equal-variance t-tests. Data consumption has no recorded unit. Archived screenshots and earlier spreadsheets may differ. This exercise measures no diagnostic outcomes.

| Metric | Android | Web | p |
|---|---:|---:|---:|
| Speed (ms) | 120.84 | 258.8 | 6.792e-44 |
| Response (s) | 1.264 | 2.7 | 5.423e-28 |
| Satisfaction | 4.64 | 3.6 | 1.625e-9 |
| Usability | 4.468 | 3.64 | 1.577e-11 |
| Task time (s) | 45.92 | 68.96 | 7.608e-19 |
| Error rate | 0.28 | 1.6 | 6.186e-9 |
| Data consumption | 30.15 | 28 | 0.01704 |

## Installation and Setup

Use Flutter with Dart 3.11 or later and Python 3.12 as in the Docker image. Run the backend commands inside `backend` and the client commands inside `frontend`. Keep the two processes in separate terminals.

```sh
python -m pip install -r requirements.txt
python -m unittest -v test_assessments
python app.py
```

For a fresh local environment copy `.env.example` to `.env` before starting the server. Preserve existing credentials and keep local files out of Git. The example selects SQLite. For an isolated run in a workspace with cloud credentials, set `SENTRY_LOAD_ENV=0` and explicitly provide a disposable `DATABASE_URL`. The automated API tests isolate their own SQLite database and do not load cloud settings.

```sh
flutter pub get
flutter test
flutter run -d chrome --web-port=8080 --dart-define=API_BASE_URL=http://localhost:5000
```

The default client targets the hosted API. A saved server override takes precedence. Changing servers signs the clinician out. Docker defaults to 7860, while the local server defaults to 5000. Configure `WEB_ORIGINS` for additional web origins.

### Deployment checklist

Use the [backend settings template](backend/.env.example) to configure the host. Keep live credentials in the hosting provider's secret store.

1. Rotate credentials if exposed. Set a fresh random `JWT_SECRET_KEY` of at least 32 characters in the hosting secret store. Production and Hugging Face Spaces require a stable key across workers. Local development alone can use a temporary key.
2. Create the private `clinical-private` bucket or configure `PRIVATE_MEDIA_BUCKET` to point at an existing private bucket. The storage client needs permission to inspect it and upload and download objects. Make the legacy `clinical-images` bucket private as well. Existing Supabase public references from the configured project are read through the authenticated server. Verify retention and revoke prior public access separately.
3. Set `CLINICIAN_TEAM_IDS` to the comma-separated database IDs of verified staff who should share one departmental view. Others can access only their records. Case completion and correction remain with the author. Review existing assignments before rollout. List views show one latest visit per patient. Analytics selects the latest completed assessment. Patient history retains all visits.
4. Release clients with authenticated prediction support together with the backend. Confirm login, photos, uploads and exports in staging. Older clients require an update. Do not publish historical patient images, logs or credentials. Removing local files from tracking does not erase old commits.
5. See [test evidence](testing_reports/README.md) for the difference between executed tests, plans and historical simulations. The current regression tests use synthetic data and controlled model outputs.

## API Reference

### POST /auth/signup (Clinician Registration)

* **Payload**:
  ```json
  {
    "name": "Dr. Sanhith",
    "email": "doctor@gmail.com",
    "password": "<unique password with letters, numbers and a symbol>"
  }
  ```
* **Response (Success)**:
  ```json
  {
    "success": true,
    "access_token": "eyJhbGciOi...",
    "user": {
      "id": 1,
      "name": "Dr. Sanhith",
      "email": "doctor@gmail.com",
      "photo_path": ""
    }
  }
  ```

### POST /predict_full (Hybrid AI Scoring Endpoint)

Requires an authenticated bearer token and a pending case owned by that clinician. Successful responses contain `saved: true`. The legacy completion route only acknowledges existing results.

* **Type**: `Multipart Form-Data`
* **Parameters**:
  * `case_id`: `123` (Integer)
  * `clinical_json`: Stringified diagnostic variables JSON.
  * `image`: Lesion image file (File upload).
* **Response**:
  ```json
  {
    "success": true,
    "saved": true,
    "finalRiskScore": 76.48,
    "clinicalRiskScore": 82.0,
    "visualRiskScore": 68.2,
    "riskCategory": "High Risk",
    "biopsyRecommendation": "Urgent Biopsy Required",
    "confidence": "85%",
    "riskExplanation": [
      "Duration > 3 weeks",
      "Induration present on palpation",
      "Irregular lesion margins detected"
    ],
    "clinicalSuggestions": [
      "Oral Squamous Cell Carcinoma",
      "Potentially malignant disorder"
    ]
  }
  ```

---

## Future Roadmap

- [ ] **Model validation**: Establish patient-level splits and evaluate calibration and performance against independent outcomes.
- [ ] **Retraining & Expansion**: Re-train the CNN model with 10,000+ clinical images across diverse demographic profiles.
- [ ] **Cross-Platform Release**: Deploy to Apple App Store for native iOS device support.

---

## Contributors

* **Thikkavarapu Sanhith** - Lead Developer & AI Researcher
