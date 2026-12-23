FROM python:3.12-slim

# Без .pyc-файлів; логи одразу видно в `docker compose logs` і `kubectl logs`
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Спершу лише залежності — цей шар кешується, поки requirements.txt не зміниться
COPY app/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app/ .

# Застосунок працює без прав root (числовий UID потрібен для runAsNonRoot у Kubernetes)
RUN useradd --uid 1000 --no-create-home django
USER 1000

EXPOSE 8000

# Створюємо таблиці в БД, потім запускаємо gunicorn (runserver — лише для розробки).
# --worker-tmp-dir: службові файли gunicorn у пам'яті, а не на диску контейнера
CMD ["sh", "-c", "python manage.py migrate --noinput && exec gunicorn goit.wsgi:application --bind 0.0.0.0:8000 --workers 2 --worker-tmp-dir /dev/shm --access-logfile -"]
