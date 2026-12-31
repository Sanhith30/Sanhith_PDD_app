FROM python:3.12-slim

# Set environment variables
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    APP_ENV=production \
    PORT=7860

WORKDIR /code

# Install system dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libpq-dev \
    libgl1 \
    libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*

# Install python packages
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy application files
COPY app.py auth.py database.py media.py models.py visual_analysis.py ./
COPY clinical_model.pkl oral_risk_mobilenet_cv_grouped.h5 ./
RUN useradd --create-home --uid 1000 sentry && mkdir -p logs temp_uploads static && chown sentry:sentry logs temp_uploads static
ENV HOME=/home/sentry
USER sentry

# Expose default Hugging Face Space port
EXPOSE 7860

# Run uvicorn server on port 7860
CMD ["sh", "-c", "uvicorn app:app --no-access-log --host 0.0.0.0 --port $PORT"]
