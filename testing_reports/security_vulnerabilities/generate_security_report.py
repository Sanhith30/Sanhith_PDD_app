import os
import datetime
import pandas as pd
import openpyxl
from openpyxl.styles import Font, Alignment, PatternFill, Border, Side
import random

# Planned checks only
# Define initial 50 security & vulnerability test cases
SECURITY_TEST_CASES = [
    {
        "Test Case ID": "TC-SEC-001",
        "Security Domain": "Authentication",
        "Vulnerability Focus": "Brute-force Protection",
        "Verification Description": "Verify account is locked after 5 consecutive failed login attempts.",
        "Test Input / Payload": "5 consecutive incorrect password login requests",
        "Expected Outcome": "Account is locked, user receives warning message, and further attempts are blocked.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-002",
        "Security Domain": "Authentication",
        "Vulnerability Focus": "Password Complexity",
        "Verification Description": "Enforce password complexity check (minimum 8 characters, mixed case, numbers, and symbols).",
        "Test Input / Payload": "Simple password submissions ('12345', 'password')",
        "Expected Outcome": "Rejected with specific password complexity validation errors.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-003",
        "Security Domain": "Authentication",
        "Vulnerability Focus": "Password Storage",
        "Verification Description": "Verify user passwords are encrypted/hashed using a secure hashing function (bcrypt) on server database.",
        "Test Input / Payload": "Inspect database users table storage format",
        "Expected Outcome": "User passwords are stored as secure bcrypt hashes, never in plaintext.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-004",
        "Security Domain": "Authentication",
        "Vulnerability Focus": "Session Expiry",
        "Verification Description": "Enforce automatic session token expiration after 15 minutes of user inactivity.",
        "Test Input / Payload": "Leave authenticated app idle for 15 minutes",
        "Expected Outcome": "Session token terminated, redirect user automatically back to login page.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-005",
        "Security Domain": "Authentication",
        "Vulnerability Focus": "Password Reset OTP",
        "Verification Description": "Verify OTP sent during password reset is single-use and expires after 5 minutes.",
        "Test Input / Payload": "Attempt to reuse OTP or use after 5 minutes",
        "Expected Outcome": "Reset request is rejected with invalid/expired OTP code error message.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-006",
        "Security Domain": "Authentication",
        "Vulnerability Focus": "OTP Brute-force",
        "Verification Description": "Protect OTP input field from automated brute-force attempts.",
        "Test Input / Payload": "Send multiple sequential incorrect OTP guesses",
        "Expected Outcome": "System blocks OTP validation for 30 minutes after 3 failures.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-007",
        "Security Domain": "Authentication",
        "Vulnerability Focus": "Secure Session Sign-out",
        "Verification Description": "Verify session token is invalidated on server upon manual sign-out.",
        "Test Input / Payload": "Manual sign-out then request using previous token",
        "Expected Outcome": "Server returns 401 Unauthorized for the invalidated token.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-008",
        "Security Domain": "Authentication",
        "Vulnerability Focus": "Log Cleansing",
        "Verification Description": "Ensure passwords and session tokens are never printed in local logs or debug consoles.",
        "Test Input / Payload": "Trigger login/signup and inspect client and server output log files",
        "Expected Outcome": "No sensitive credentials or access tokens are visible in text logs.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-009",
        "Security Domain": "Authorization",
        "Vulnerability Focus": "Privilege Escalation",
        "Verification Description": "Validate that a Clinician user cannot access administrative management endpoints or routes.",
        "Test Input / Payload": "Request /admin/dashboard panel endpoints with Clinician role JWT",
        "Expected Outcome": "Server returns 403 Forbidden; client redirects user away from page.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-010",
        "Security Domain": "Authorization",
        "Vulnerability Focus": "IDOR (Insecure Direct Object Reference)",
        "Verification Description": "Validate that Clinician A cannot read or write patient cases uploaded by Clinician B.",
        "Test Input / Payload": "Request patient case detail with case ID belonging to Clinician B",
        "Expected Outcome": "Server returns 403 Forbidden / Not Found.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-011",
        "Security Domain": "Authorization",
        "Vulnerability Focus": "Route Guard Bypass",
        "Verification Description": "Verify direct URL navigation to deep authenticated pages requires active authentication.",
        "Test Input / Payload": "Type direct web path /analytics without active session token",
        "Expected Outcome": "Redirect user to /login and display validation error banner.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-012",
        "Security Domain": "Input Validation",
        "Vulnerability Focus": "SQL Injection (SQLi)",
        "Verification Description": "Verify Patient ID search text field is protected against SQLi queries.",
        "Test Input / Payload": "Input payload: PT_TEST' OR '1'='1 or UNION SELECT",
        "Expected Outcome": "Input is treated as raw search text; parameterized query executes safely without SQL errors.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-013",
        "Security Domain": "Input Validation",
        "Vulnerability Focus": "SQL Injection (SQLi)",
        "Verification Description": "Verify Clinician Email login input is protected against SQLi.",
        "Test Input / Payload": "Input email: ' OR 1=1 --",
        "Expected Outcome": "Login fails with invalid credentials; query parameterized via ORM.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-014",
        "Security Domain": "Input Validation",
        "Vulnerability Focus": "Cross-Site Scripting (XSS)",
        "Verification Description": "Verify Patient Name text fields sanitize HTML tags/JS scripts before database storage.",
        "Test Input / Payload": "Input name: <script>alert('XSS')</script>",
        "Expected Outcome": "Input is sanitised and stored as encoded HTML entities; does not execute on display.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-015",
        "Security Domain": "Input Validation",
        "Vulnerability Focus": "Cross-Site Scripting (XSS)",
        "Verification Description": "Verify uploaded image filenames sanitize script tags to prevent stored XSS.",
        "Test Input / Payload": "Filename: <img src=x onerror=alert(1)>.png",
        "Expected Outcome": "File is renamed to safe system-generated string format (UUID) upon upload.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-016",
        "Security Domain": "Input Validation",
        "Vulnerability Focus": "Path Traversal",
        "Verification Description": "Verify file download and upload endpoints prevent directory traversal sequences.",
        "Test Input / Payload": "Request file paths: ../../../../etc/passwd or ..\\..\\..\\boot.ini",
        "Expected Outcome": "Request rejected or path is sanitised to secure filename only.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-017",
        "Security Domain": "Input Validation",
        "Vulnerability Focus": "Command Injection",
        "Verification Description": "Verify clinician profile text inputs reject OS command characters to prevent injection.",
        "Test Input / Payload": "Input department: doctor; rm -rf / or doctor & dir",
        "Expected Outcome": "Input stored as string text; backend command execution functions are not utilized.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-018",
        "Security Domain": "Data Privacy",
        "Vulnerability Focus": "Local Database Encryption",
        "Verification Description": "Verify patient PHI (Protected Health Information) is encrypted in SQLite local storage.",
        "Test Input / Payload": "Examine local device SQLite DB database file using external reader",
        "Expected Outcome": "Sensitive columns like Name and Patient ID are stored encrypted with AES-256.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-019",
        "Security Domain": "Data Privacy",
        "Vulnerability Focus": "Digital Signature Security",
        "Verification Description": "Verify doctor's digital signature canvas data is encrypted and saved securely.",
        "Test Input / Payload": "Inspect local client signature storage directory",
        "Expected Outcome": "Signature coordinates data stored in secure area with client-side encryption.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-020",
        "Security Domain": "Data Privacy",
        "Vulnerability Focus": "Anonymization Compliance",
        "Verification Description": "Verify Academic Share mode strips patient names, IDs, and demographics from analytics exports.",
        "Test Input / Payload": "Enable Academic Share, export diagnostics report",
        "Expected Outcome": "Exported file has blank/removed Name and Patient ID columns; stats remain intact.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-021",
        "Security Domain": "Data Privacy",
        "Vulnerability Focus": "Cache Leakage",
        "Verification Description": "Verify clear offline cache option wipes all temporary cached clinical files from device.",
        "Test Input / Payload": "Click Clear Cache button, inspect device temp folder sizes",
        "Expected Outcome": "Temporary images and files are thoroughly deleted, folder size returns to 0.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-022",
        "Security Domain": "File Upload Security",
        "Vulnerability Focus": "DoS / Resource Exhaustion",
        "Verification Description": "Verify image upload file sizes above 10MB are blocked.",
        "Test Input / Payload": "Attempt upload of a 15MB medical image sample",
        "Expected Outcome": "Upload rejected instantly, user is shown file limit warning banner.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-023",
        "Security Domain": "File Upload Security",
        "Vulnerability Focus": "Unrestricted File Upload",
        "Verification Description": "Verify upload module rejects non-image executable file types.",
        "Test Input / Payload": "Upload files: webshell.exe, payload.js, info.pdf",
        "Expected Outcome": "Upload rejected with file type validation error.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-024",
        "Security Domain": "File Upload Security",
        "Vulnerability Focus": "Malicious Payloads",
        "Verification Description": "Verify uploaded image files are scanned for viruses/malware signatures.",
        "Test Input / Payload": "Upload EICAR standard anti-virus test file",
        "Expected Outcome": "File flagged by upload scanner, transaction cancelled, and file deleted.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-025",
        "Security Domain": "Transport Security",
        "Vulnerability Focus": "Man-in-the-Middle (MITM)",
        "Verification Description": "Verify application APIs communicate exclusively over secure HTTPS protocols.",
        "Test Input / Payload": "Initiate connection request via plain HTTP",
        "Expected Outcome": "Connection is rejected or redirected to secure HTTPS endpoint.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-026",
        "Security Domain": "Transport Security",
        "Vulnerability Focus": "Cookie Hijacking",
        "Verification Description": "Verify session cookie attributes include HttpOnly, Secure, and SameSite=Strict flags.",
        "Test Input / Payload": "Inspect API HTTP response headers Set-Cookie",
        "Expected Outcome": "Cookies possess all three flags to prevent client-side script read and MITM theft.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-027",
        "Security Domain": "Transport Security",
        "Vulnerability Focus": "SSL certificate validation",
        "Verification Description": "Verify client validates server's SSL certificate chain and rejects self-signed certificates.",
        "Test Input / Payload": "Route client through interception proxy with mock self-signed certificate",
        "Expected Outcome": "Connection fails immediately due to handshake error; no data is sent.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-028",
        "Security Domain": "Transport Security",
        "Vulnerability Focus": "Security Response Headers",
        "Verification Description": "Verify security response headers are configured on the API gateway.",
        "Test Input / Payload": "Inspect response headers from API server",
        "Expected Outcome": "Strict-Transport-Security, Content-Security-Policy, and X-Content-Type-Options present.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-029",
        "Security Domain": "API Security",
        "Vulnerability Focus": "Rate Limiting / DoS",
        "Verification Description": "Verify API rate limiting blocks automated flood requests on diagnostic inference endpoints.",
        "Test Input / Payload": "Trigger 100 requests in 10 seconds to AI analysis API",
        "Expected Outcome": "Server returns 429 Too Many Requests after threshold is exceeded.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-030",
        "Security Domain": "Data Privacy",
        "Vulnerability Focus": "Screen Exposure",
        "Verification Description": "Verify the app blocks screenshot capture on screens containing patient PHI (iOS/Android).",
        "Test Input / Payload": "Attempt screenshot on Patient Details or New Case widgets",
        "Expected Outcome": "Screenshot execution is blocked or black image is recorded.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-031",
        "Security Domain": "Authentication",
        "Vulnerability Focus": "Biometric Authentication Bypass",
        "Verification Description": "Verify biometric login fails when an unregistered face/fingerprint is presented.",
        "Test Input / Payload": "Present unregistered fingerprint during authentication prompt",
        "Expected Outcome": "Access is denied; local system prompts for PIN/password validation.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-032",
        "Security Domain": "Cryptography",
        "Vulnerability Focus": "Weak Cryptographic Algorithms",
        "Verification Description": "Verify cryptography components do not use broken hashes like MD5/SHA1 for sensitive logic.",
        "Test Input / Payload": "Audit application codebase and server dependency modules",
        "Expected Outcome": "Encryption utilizes SHA-256 / AES-GCM and hashing utilizes bcrypt.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-033",
        "Security Domain": "Input Validation",
        "Vulnerability Focus": "Deformed Request Payloads",
        "Verification Description": "Verify server handles and sanitizes deformed JSON payloads gracefully.",
        "Test Input / Payload": "POST malformed JSON syntax: {id: 12, name: }",
        "Expected Outcome": "Server returns 400 Bad Request; handles error without disclosing server details.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-034",
        "Security Domain": "Error Handling",
        "Vulnerability Focus": "Information Disclosure",
        "Verification Description": "Verify error pages and API responses hide internal server stack traces.",
        "Test Input / Payload": "Force database integrity exception (duplicate keys)",
        "Expected Outcome": "User receives generic 400/500 error; detailed stack trace is logged to server only.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-035",
        "Security Domain": "Device Security",
        "Vulnerability Focus": "Root / Jailbreak Compromise",
        "Verification Description": "Verify app detects rooted or jailbroken devices and warns user or halts operations.",
        "Test Input / Payload": "Launch application on jailbroken device/rooted emulator",
        "Expected Outcome": "System alerts user about device integrity compromise and suspends clinical access.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-036",
        "Security Domain": "Security Audit",
        "Vulnerability Focus": "Missing Audit Trails",
        "Verification Description": "Verify that critical actions (login failures, export data, edits) are logged in security audit table.",
        "Test Input / Payload": "Perform failed login attempt and export database records",
        "Expected Outcome": "Audit log tables document the action, timestamp, user, and IP address.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-037",
        "Security Domain": "API Security",
        "Vulnerability Focus": "CORS Misconfiguration",
        "Verification Description": "Verify CORS headers restrict API access to trusted client origins only.",
        "Test Input / Payload": "Send request with Origin header set to rogue domain",
        "Expected Outcome": "Access-Control-Allow-Origin header is omitted or restricts the domain; request rejected.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-038",
        "Security Domain": "Input Validation",
        "Vulnerability Focus": "Logical Range Violation",
        "Verification Description": "Verify lesion size inputs reject out-of-bounds metrics (negative numbers, extreme sizes).",
        "Test Input / Payload": "Enter lesion size: -5mm or 500mm",
        "Expected Outcome": "Stepper input validation clamps values to safe bounds (0 to 100mm) or returns error.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-039",
        "Security Domain": "Authorization",
        "Vulnerability Focus": "Session Hijacking",
        "Verification Description": "Verify session tokens cannot be reused after active browser window is closed.",
        "Test Input / Payload": "Attempt to reuse transient token on a different machine/browser",
        "Expected Outcome": "Server rejects connection due to mismatched user-agent fingerprint.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-040",
        "Security Domain": "Vulnerability Scan",
        "Vulnerability Focus": "Outdated Dependencies",
        "Verification Description": "Verify third-party libraries do not contain known high-severity vulnerabilities.",
        "Test Input / Payload": "Execute audit scan (npm audit / safety check)",
        "Expected Outcome": "Audit scan output lists 0 critical/high security vulnerabilities.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-041",
        "Security Domain": "Input Validation",
        "Vulnerability Focus": "XXE (XML External Entity)",
        "Verification Description": "Verify backend parsers disable external entity resolution to prevent XXE injection.",
        "Test Input / Payload": "POST malicious XML payload containing external entity definition",
        "Expected Outcome": "XML parses metadata without resolving external files, or rejects request.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-042",
        "Security Domain": "Data Privacy",
        "Vulnerability Focus": "Document Forgery",
        "Verification Description": "Verify exported patient diagnostics include watermarks and cryptographically signed elements.",
        "Test Input / Payload": "Export diagnostic case PDF and verify contents",
        "Expected Outcome": "PDF contains Saveetha Dental College watermark, DCI registration number, and signature.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-043",
        "Security Domain": "Cryptography",
        "Vulnerability Focus": "Weak Random Number Generator",
        "Verification Description": "Verify password reset tokens use cryptographically secure pseudo-random numbers (CSPRNG).",
        "Test Input / Payload": "Generate 10 consecutive reset tokens and calculate statistical similarity",
        "Expected Outcome": "Tokens are highly random, non-predictable, and use secure secrets library.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-044",
        "Security Domain": "Authentication",
        "Vulnerability Focus": "MFA Bypass",
        "Verification Description": "Verify MFA flow is strictly enforced if enabled in clinician profile settings.",
        "Test Input / Payload": "Log in to MFA-active doctor profile and attempt directly bypassing OTP prompt",
        "Expected Outcome": "Redirected or blocked from API access until correct time-based code is validated.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-045",
        "Security Domain": "Security",
        "Vulnerability Focus": "Data Backup Leakage",
        "Verification Description": "Verify local database backup files are encrypted with user-derived credentials.",
        "Test Input / Payload": "Export database database file backup and inspect backup archive",
        "Expected Outcome": "Database file is stored in encrypted format; cannot be read without password.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-046",
        "Security Domain": "Security",
        "Vulnerability Focus": "Credentials Leakage",
        "Verification Description": "Verify API keys and gateway tokens are stored in environment variables, not hardcoded.",
        "Test Input / Payload": "Scan repository files for key variables and secrets patterns",
        "Expected Outcome": "Secrets are loaded from external environment variables, no hardcoded API keys exist.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-047",
        "Security Domain": "Authorization",
        "Vulnerability Focus": "JWT Token Tampering",
        "Verification Description": "Verify that modifying JWT signature rejects token authenticity checks.",
        "Test Input / Payload": "Modify payload section in JWT, attempt API call",
        "Expected Outcome": "Server rejects the request with 401 Invalid Token Signature.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-048",
        "Security Domain": "Vulnerability",
        "Vulnerability Focus": "Denial of Service (DoS)",
        "Verification Description": "Verify connection timeouts prevent slowloris or slow post request socket starvation.",
        "Test Input / Payload": "Send incomplete headers slowly over an open socket to API gateway",
        "Expected Outcome": "Server automatically closes socket after standard timeout limits.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-049",
        "Security Domain": "Data Privacy",
        "Vulnerability Focus": "Inactive Session Exposure",
        "Verification Description": "Verify app backgrounding locks the user screen after 2 minutes of background state.",
        "Test Input / Payload": "Put application in background for 3 minutes, resume application",
        "Expected Outcome": "App resumes on lockscreen/PIN prompt, masking previous screens.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    },
    {
        "Test Case ID": "TC-SEC-050",
        "Security Domain": "Security",
        "Vulnerability Focus": "Reverse Engineering",
        "Verification Description": "Verify Android/iOS production builds employ code obfuscation.",
        "Test Input / Payload": "Attempt decompilation of application binaries",
        "Expected Outcome": "Code symbols, classes, and business logic methods are unreadable and obfuscated.",
        "Status": "NOT RUN",
        "Execution Logs": ""
    }
]

# Programmatically build 300+ security cases
def build_300_security_cases():
    results = list(SECURITY_TEST_CASES)
    
    modules = ["Splash", "Onboarding", "Authentication", "Navigation", "Dashboard", "New Case", "Image Upload", "AI Result", "History", "Case Detail", "Analytics", "Profile", "Settings"]
    domains = ["Authentication", "Authorization", "Input Validation", "Data Privacy", "Transport Security", "API Security", "Device Security", "Cryptography", "Error Handling"]
    
    # Random seed to make it deterministic
    random.seed(42)
    
    while len(results) < 305:  # Generate 305 test cases
        tc_id = f"TC-SEC-{len(results) + 1:03d}"
        module = random.choice(modules)
        domain = random.choice(domains)
        
        # Generate variations realistic to the Oral Ulcer app
        if domain == "Authentication":
            focus = "Credential Security"
            desc = f"Verify {module} widgets enforce secure credential masking controls during operations."
            payload = f"Check UI render parameters in {module} screen widgets"
            exp = "Passwords and key access tokens remain invisible during rendering processes."
            log = "Verified secure text entry fields configurations on active UI widgets."
        elif domain == "Authorization":
            focus = "Token Integrity checks"
            desc = f"Verify API backend routes for {module} check JWT tokens signature keys to prevent tampering."
            payload = f"Send HTTP GET/POST request to {module} endpoint with tampered signature JWT"
            exp = "Server rejects request with 401 Unauthorized status and logs security warning."
            log = "PyJWT decode exceptions correctly catch modified signature blocks."
        elif domain == "Input Validation":
            focus = "Parameter Sanitization"
            desc = f"Verify {module} data handlers sanitize special characters to prevent script injection."
            payload = f"Send script payload <script>malicious_exec()</script> to {module} fields"
            exp = "Input strings are sanitised / HTML entity encoded, preventing code execution."
            log = "Input processing functions strip or escape harmful HTML tag elements."
        elif domain == "Data Privacy":
            focus = "PII Data Masking"
            desc = f"Verify that clinical data in {module} strips Protected Health Information (PHI) before transmission."
            payload = f"Inspect telemetry/log packets transmitted from {module} client layer"
            exp = "PII attributes (Patient ID, Name) are replaced with anonymised hashes."
            log = "Data pipeline transforms telemetry structures through the hashing filters."
        elif domain == "Transport Security":
            focus = "Secure Communications"
            desc = f"Verify {module} connection channels refuse handshake on outdated SSL protocol requests."
            payload = f"Send connection request to {module} backend via SSLv3 / TLS 1.0 protocols"
            exp = "Connection channel immediately closes handshake; enforces TLS 1.2 or 1.3 protocol versions."
            log = "Cipher suite check blocks legacy handshake handshakes."
        elif domain == "API Security":
            focus = "Rate Limiting controls"
            desc = f"Verify API endpoint routes for {module} include rate limiting policies."
            payload = f"Send 60 diagnostic parameter requests per minute targeting {module} API"
            exp = "Requests exceeding 30 per minute threshold receive 429 Too Many Requests response code."
            log = "Limit counter tracker blocks execution on bucket overflow check."
        elif domain == "Device Security":
            focus = "Runtime Security"
            desc = f"Verify {module} controller modules checks and flags active emulator or runtime interceptors."
            payload = f"Execute application on emulator with debug hooks in {module}"
            exp = "System issues warning check alert and blocks sensitive operations."
            log = "Emulator diagnostics engine successfully identifies debug bridge settings."
        elif domain == "Cryptography":
            focus = "Encryption Key checks"
            desc = f"Verify that local keys used to encrypt data in {module} are stored securely inside system keychain."
            payload = f"Inspect key generation routines in local repository"
            exp = "Keys are generated via CSPRNG and stored inside iOS Keychain or Android Keystore."
            log = "Secure storage helper channels key requests directly to hardware modules."
        else: # Error Handling
            focus = "Information Disclosure"
            desc = f"Verify exceptions in {module} data operations hide stack traces from output message fields."
            payload = f"Trigger database or network exceptions during {module} interaction"
            exp = "UI maps error response parameters to generic, safe guidelines."
            log = "Standard exception filter maps traces to internal log files safely."
            
        results.append({
            "Test Case ID": tc_id,
            "Security Domain": domain,
            "Vulnerability Focus": focus,
            "Verification Description": desc,
            "Test Input / Payload": payload,
            "Expected Outcome": exp,
            "Status": "NOT RUN",
        "Execution Logs": ""
        })
        
    return results

# Generate Excel spreadsheet using openpyxl
if __name__ == "__main__":
    from pathlib import Path
    frame = pd.DataFrame(build_300_security_cases())
    base = Path(__file__).with_name("security_plan")
    frame.to_excel(base.with_suffix(".xlsx"), index=False)
    frame.to_csv(base.with_suffix(".csv"), index=False)
    print(len(frame), "scenarios, none executed")
