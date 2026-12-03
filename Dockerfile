FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY agent.py .

# run as a non-root user; logs/ is where reports are written
RUN useradd --system --uid 10001 agent \
 && mkdir -p /app/logs \
 && chown -R agent /app
USER 10001

CMD ["python", "agent.py"]
