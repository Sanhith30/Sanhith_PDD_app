import os
import requests
import smtplib
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
import time

if __name__ == "__main__":
    from dotenv import load_dotenv
    load_dotenv(interpolate=False)
    receiver = os.environ["TEST_EMAIL"]
    code = "123456"

    print("--- Testing Google Apps Script ---")
    script_url = os.environ.get("GMAIL_SCRIPT_URL")
    if script_url and os.environ.get("GMAIL_SCRIPT_SECRET"):
        start = time.time()
        try:
            payload = {
                "secret": os.environ["GMAIL_SCRIPT_SECRET"],
                "to": receiver,
                "subject": "Saveetha Oral Sentry - Test Code",
                "html": f"<p>Test code: {code}</p>"
            }
            r = requests.post(script_url, json=payload, timeout=10)
            print(f"Google Apps Script Status: {r.status_code}, Time: {time.time() - start:.2f}s")
        except Exception as e:
            print(f"Google Apps Script Failed: {type(e).__name__}, Time: {time.time() - start:.2f}s")
    else:
        print("Google Apps Script URL not set.")

    print("\n--- Testing Brevo API ---")
    brevo_key = os.environ.get("BREVO_API_KEY")
    sender_email = os.environ.get("SENDER_EMAIL") or os.environ.get("SMTP_USER")
    if brevo_key and sender_email:
        start = time.time()
        try:
            url = "https://api.brevo.com/v3/smtp/email"
            headers = {
                "accept": "application/json",
                "api-key": brevo_key,
                "content-type": "application/json"
            }
            payload = {
                "sender": {"name": "Saveetha Oral Sentry", "email": sender_email},
                "to": [{"email": receiver}],
                "subject": "Saveetha Oral Sentry - Test Code",
                "htmlContent": f"<p>Test code: {code}</p>"
            }
            r = requests.post(url, json=payload, headers=headers, timeout=10)
            print(f"Brevo Status: {r.status_code}, Time: {time.time() - start:.2f}s")
        except Exception as e:
            print(f"Brevo Failed: {type(e).__name__}, Time: {time.time() - start:.2f}s")
    else:
        print("Configure BREVO_API_KEY and a verified SENDER_EMAIL to test Brevo.")

    print("\n--- Testing Resend API ---")
    resend_key = os.environ.get("RESEND_API_KEY")
    if resend_key:
        start = time.time()
        try:
            url = "https://api.resend.com/emails"
            headers = {
                "Authorization": f"Bearer {resend_key}",
                "Content-Type": "application/json"
            }
            sender_email = os.environ.get("SENDER_EMAIL", "onboarding@resend.dev")
            payload = {
                "from": f"Saveetha Oral Sentry <{sender_email}>",
                "to": [receiver],
                "subject": "Saveetha Oral Sentry - Test Code",
                "html": f"<p>Test code: {code}</p>"
            }
            r = requests.post(url, json=payload, headers=headers, timeout=10)
            print(f"Resend Status: {r.status_code}, Time: {time.time() - start:.2f}s")
        except Exception as e:
            print(f"Resend Failed: {type(e).__name__}, Time: {time.time() - start:.2f}s")
    else:
        print("Resend API key not set.")

    print("\n--- Testing SMTP Fallback ---")
    smtp_host = os.environ.get("SMTP_HOST")
    smtp_user = os.environ.get("SMTP_USER")
    smtp_pass = os.environ.get("SMTP_PASS")
    smtp_port = int(os.environ.get("SMTP_PORT", 587))
    if smtp_user and smtp_pass:
        start = time.time()
        try:
            msg = MIMEMultipart()
            msg['From'] = smtp_user
            msg['To'] = receiver
            msg['Subject'] = "Saveetha Oral Sentry - Test Code"
            msg.attach(MIMEText(f"Test code: {code}", 'plain'))

            server = smtplib.SMTP(smtp_host, smtp_port, timeout=10)
            server.starttls()
            server.login(smtp_user, smtp_pass)
            server.send_message(msg)
            server.quit()
            print(f"SMTP Success, Time: {time.time() - start:.2f}s")
        except Exception as e:
            print(f"SMTP Failed: {type(e).__name__}, Time: {time.time() - start:.2f}s")
    else:
        print("SMTP credentials not set.")
