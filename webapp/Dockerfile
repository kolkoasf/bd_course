FROM python:3.11-slim

WORKDIR /app

COPY webapp/requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt

COPY webapp/ /app/
COPY queries/ /app/queries/

ENV PYTHONPATH=/app

EXPOSE 5000

CMD ["python", "/app/app.py"]