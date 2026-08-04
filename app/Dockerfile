# Multi-stage-lite build: small, non-root, production-serving via gunicorn
FROM python:3.12-slim

WORKDIR /app

# Install deps first (separate layer) so code changes don't bust the
# dependency cache and slow down every CI build
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app.py .

# Run as non-root - basic container security hygiene
RUN useradd --create-home appuser
USER appuser

EXPOSE 8080

CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "app:app"]
