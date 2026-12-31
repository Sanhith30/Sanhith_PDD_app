"""Local integration tests. Run in their own process, with no hosted services."""
import io
import json
import os
import tempfile
import unittest
from unittest.mock import Mock, patch
from pathlib import Path
from PIL import Image
from fastapi.testclient import TestClient

sandbox = tempfile.TemporaryDirectory()
root = Path(sandbox.name)
os.environ.update(APP_ENV="test", SPACE_ID="", SENTRY_LOAD_ENV="0", DATABASE_URL="sqlite:///" + (root / "test.db").as_posix(),
                  SENTRY_SKIP_MODELS="1", MEDIA_DIR=str(root / "media"), CLINICIAN_TEAM_IDS="",
                  JWT_SECRET_KEY="", SUPABASE_URL="", SUPABASE_KEY="")
import app
import models


def tearDownModule():
    app.engine.dispose()
    sandbox.cleanup()


class Workflow(unittest.TestCase):
    def setUp(self):
        if app.engine.url.database != (root / "test.db").as_posix():
            raise RuntimeError("Refusing to reset a non-test database")
        models.Base.metadata.drop_all(app.engine)
        models.Base.metadata.create_all(app.engine)
        self.client = TestClient(app.app)
        self.addCleanup(self.client.close)
        os.environ["CLINICIAN_TEAM_IDS"] = ""
        self.first, self.second = self.signup("first"), self.signup("second")
        self.patient = dict(patient_id="P1", name="Example", age=36, sex="Female",
                            doctor_id="999", last_updated=100)
        self.assertEqual(self.client.post("/patients", json=self.patient, headers=self.first).status_code, 200)
        self.case = self.visit()
        image = io.BytesIO()
        Image.new("RGB", (32, 32), "grey").save(image, format="PNG")
        self.image = image.getvalue()
        self.fields = {k: 0 if v.annotation is int else "No"
                       for k, v in app.ClinicalInput.model_fields.items()}
        self.fields.update(age=36, sex="Female", node_mobility="Fixed", duration="> 3 weeks", induration=1)
        app.model = Mock()
        app.model.predict_proba.return_value = [[0.25, 0.75]]
        app.image_model = Mock()
        app.image_model.predict.return_value = [[0.1]]

    def signup(self, name):
        result = self.client.post("/auth/signup", json=dict(name=name, email=name+"@gmail.com",
                                                             password="Testing!23456"))
        self.assertEqual(result.status_code, 200, result.text)
        return {"Authorization": "Bearer " + result.json()["access_token"]}

    def visit(self):
        response = self.client.post("/cases", headers=self.first,
            json=dict(patient_id="P1", patient_name="Example", doctor_id="999", created_at=100))
        return response.json()["id"]

    def predict(self, headers=None, image=None):
        return self.client.post("/predict_full", headers=self.first if headers is None else headers,
            files={"image": ("sample.png", image or self.image, "image/png")},
            data={"case_id": self.case, "clinical_json": json.dumps(self.fields)})

    def get(self, route, user=None):
        return self.client.get(route, headers=user or self.first).json()

    def test_result_and_image(self):
        response = self.predict()
        self.assertEqual(response.status_code, 200, response.text)
        result = response.json()
        self.assertEqual(result["finalRiskScore"], 72)
        self.assertEqual(result["clinicalSuggestions"], app.generate_suggestions("High"))
        self.assertEqual(result["confidence"], "75.0%")
        self.assertTrue(result["saved"])
        row = self.get("/cases/1")
        self.assertEqual(row["risk_score"], 72)
        self.assertEqual(row["doctor_id"], "1")
        self.assertEqual(self.client.get(row["image_path"]).content, self.image)
        self.assertEqual(self.client.get("/static/invalid").status_code, 403)
        row["risk_score"] = 0
        self.client.put("/cases/1/complete", headers=self.first, json=row)
        self.assertEqual(self.get("/cases/1")["risk_score"], 72)

    def test_access(self):
        self.assertIn(self.predict({}).status_code, [401, 403])
        self.assertEqual(self.predict(self.second).status_code, 404)
        self.assertEqual(self.get("/cases", self.second), [])
        self.assertIsNone(self.get("/patients/P1", self.second))
        self.assertEqual(self.client.post("/patients", json=self.patient, headers=self.second).status_code, 409)
        os.environ["CLINICIAN_TEAM_IDS"] = "1,2"
        self.assertEqual(len(self.get("/cases", self.second)), 1)
        self.assertEqual(self.predict(self.second).status_code, 404)

    def test_invalid_inputs(self):
        self.assertEqual(self.predict(image=b"broken").status_code, 422)
        self.fields["age"] = 45
        self.assertEqual(self.predict().status_code, 409)
        self.assertEqual(self.get("/cases?completed=true"), [])

    def test_failed_inference(self):
        app.image_model.predict.side_effect = RuntimeError()
        self.assertEqual(self.predict().status_code, 503)
        app.image_model = None
        self.assertEqual(self.predict().status_code, 503)
        self.assertEqual(self.get("/cases/1")["status"], "Pending Image Analysis")

    def test_retry_and_snapshot(self):
        self.assertEqual(self.predict(image=b"bad").status_code, 422)
        self.assertEqual(self.predict().status_code, 200)
        snapshot = json.loads(self.get("/cases/1")["clinical_json"])
        self.assertEqual(snapshot["assessment"]["inputs"], self.fields)
        self.assertEqual(self.predict().status_code, 409)

    def test_session(self):
        self.assertIn(self.client.get("/auth/session").status_code, [401, 403])
        info = self.get("/auth/session")
        self.assertEqual(info, {"id": 1, "email": "first@gmail.com", "name": "first", "photo_path": ""})

    def test_cloud_storage_contract(self):
        service = Mock()
        with patch.object(app.media, "storage", service):
            service.get_bucket.return_value.public = True
            self.assertEqual(self.predict().status_code, 503)
            service.from_.return_value.upload.assert_not_called()
            service.get_bucket.return_value.public = False
            service.from_.return_value.download.return_value = self.image
            result = self.predict()
            self.assertEqual(result.status_code, 200)
            self.assertEqual(self.client.get(result.json()["serverImagePath"]).content, self.image)
            service.from_.return_value.upload.assert_called_once()

    def test_login_and_restore(self):
        result = self.client.post("/auth/login", json={"email": "First@gmail.com", "password": "Testing!23456"})
        self.assertEqual(result.status_code, 200)
        headers = {"Authorization": "Bearer " + result.json()["access_token"]}
        account = self.get("/auth/session", headers)
        self.assertEqual(account["email"], "first@gmail.com")
        self.assertEqual(account["id"], result.json()["user"]["id"])
        self.assertNotIn("pass_hash", account)

    def test_reset_limits(self):
        account = {"email": "first@gmail.com"}
        with patch.object(app, "send_otp_email", return_value=True):
            self.assertEqual(self.client.post("/auth/reset_password", json=account).status_code, 200)
            retry = self.client.post("/auth/reset_password", json=account)
            self.assertEqual(retry.status_code, 429)
            self.assertGreater(int(retry.headers["Retry-After"]), 0)
        for _ in range(5):
            response = self.client.post("/auth/confirm_password_reset",
                                        json=dict(account, otp="invalid", new_password="Testing!45678"))
            self.assertEqual(response.status_code, 400)
        with app.Session(app.engine) as db:
            self.assertIsNone(db.get(models.AccountSecurity, 1).reset_digest)

    def test_history_scope(self):
        self.assertEqual(self.get("/patients/P1/history", self.second), [])
        os.environ["CLINICIAN_TEAM_IDS"] = "1,2"
        self.assertEqual(len(self.get("/patients/P1/history", self.second)), 1)

    def test_password_change(self):
        payload = dict(email="first@gmail.com", old_password="Testing!23456", new_password="Updated!12345")
        url = "/auth/change_password"
        self.assertIn(self.client.post(url, json=payload).status_code, (401, 403))
        self.assertEqual(self.client.post(url, json=payload, headers=self.second).status_code, 403)
        changed = self.client.post(url, json=payload, headers=self.first)
        self.assertEqual(changed.status_code, 200)
        renewed = {"Authorization": "Bearer " + changed.json()["access_token"]}
        self.assertEqual(self.client.get("/auth/session", headers=self.first).status_code, 401)
        self.assertEqual(self.client.get("/auth/session", headers=renewed).status_code, 200)
        payload.update(old_password="Updated!12345", new_password="Testing!23456")
        self.assertEqual(self.client.post(url, json=payload, headers=renewed).status_code, 400)

    def test_reset_and_invalidation(self):
        with patch.object(app, "send_otp_email", return_value=True) as send:
            response = self.client.post("/auth/reset_password", json={"email": "first@gmail.com"})
            missing = self.client.post("/auth/reset_password", json={"email": "absent@gmail.com"})
            self.assertEqual(response.json(), missing.json())
            self.assertEqual(send.call_count, 1)
            payload = dict(email="first@gmail.com", otp=send.call_args.args[1], new_password="NewPass!12567")
            url = "/auth/confirm_password_reset"
            self.assertEqual(self.client.post(url, json=payload).status_code, 200)
            self.assertEqual(self.client.post(url, json=payload).status_code, 400)
            self.assertEqual(self.client.get("/auth/session", headers=self.first).status_code, 401)

    def test_request_size_and_cors(self):
        headers = {"Origin": app.origins[0], "Content-Type": "application/json"}
        for body in (b" " * 1048577, iter([b" " * 1048576, b" "])):
            result = self.client.post("/patients", headers={**headers, **self.first}, content=body)
            self.assertEqual(result.status_code, 413)
            self.assertEqual(result.headers["access-control-allow-origin"], headers["Origin"])
            self.assertEqual(result.headers["x-content-type-options"], "nosniff")

    def test_privacy_and_validation(self):
        response = self.client.get("/cases", headers={**self.first, "Origin": "https://other.example"})
        self.assertNotIn("access-control-allow-origin", response.headers)
        self.assertIn("no-store", response.headers["cache-control"])
        self.assertEqual(self.client.get("/docs").status_code, 404)
        bad = self.client.post("/auth/login", json={"password": "not-to-be-echoed"})
        self.assertEqual(bad.status_code, 422)
        self.assertNotIn("not-to-be-echoed", bad.text)
        self.assertEqual(self.client.post("/patients", headers=self.first,
                                         json={**self.patient, "name": " "}).status_code, 422)

    def test_history(self):
        self.assertEqual(self.predict().status_code, 200)
        self.visit()
        self.assertEqual(self.get("/cases?completed=true")[0]["id"], 1)
        self.assertEqual(self.get("/cases")[0]["id"], 2)
        result = self.client.put("/cases/1/details", headers=self.first,
                                 json=dict(patient_id="P2", patient_name="Updated"))
        self.assertEqual(result.status_code, 200)
        self.assertEqual(len(self.get("/patients/P2/history")), 2)
        self.assertEqual(self.get("/patients/P1/history"), [])

    def test_patient_photo(self):
        response = self.client.post("/patients/profile_photo", headers=self.first,
            files={"photo": ("portrait.png", self.image)}, data={"patient_id": "P1"})
        self.patient["photo_path"] = response.json()["photo_path"]
        self.assertEqual(self.client.post("/patients", json=self.patient, headers=self.first).status_code, 200)
        self.assertEqual(self.client.get(self.get("/patients/P1")["photo_path"]).content, self.image)

    def test_boundaries(self):
        self.assertEqual([app.classify_risk(n)[0] for n in [39, 40, 74, 75]],
                         ["Low", "Intermediate", "Intermediate", "High"])


if __name__ == "__main__":
    unittest.main()
