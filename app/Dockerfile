# PayNaira application container
# Base image: python:3.12-slim (Debian-based)
FROM python:3.12-slim

WORKDIR /app

# Patch OS-level packages in the base image. This addresses the majority
# of CVE findings that accumulate in the base image between rebuilds
# (glibc, util-linux, login, etc.) even when application code hasn't
# changed.
#
# Note: perl-base is an essential Debian package (a hard dependency of
# dpkg itself) and cannot be safely removed with apt-get purge without
# --allow-remove-essential, which risks breaking the package manager.
# Remaining Perl-related CVE findings in scan results are accepted and
# documented as monitored risk rather than force-removed - see
# PRIAC-002 vulnerability management notes for this workload.
RUN apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/*

# Install dependencies first (separate layer) so code changes don't bust
# the dependency cache and slow down every CI build
COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir -r requirements.txt

COPY app.py .

# Run as non-root - basic container security hygiene
RUN useradd --create-home appuser
USER appuser

EXPOSE 8080

CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "app:app"]