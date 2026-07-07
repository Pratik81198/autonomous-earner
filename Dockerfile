FROM python:3.11-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY dry_run_bot.py .

# Expose standard web port
EXPOSE 8000

# Run in production mode, use environment variable PORT or default to 8000
CMD python dry_run_bot.py --production --port ${PORT:-8000}
