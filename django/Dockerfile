FROM python:3.12-slim

# Без .pyc-файлів; логи одразу видно в `docker compose logs`
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Спершу лише залежності — цей шар кешується, поки requirements.txt не зміниться
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

EXPOSE 8000

# Створюємо таблиці в БД, потім запускаємо сервер Django
CMD ["sh", "-c", "python manage.py migrate --noinput && python manage.py runserver 0.0.0.0:8000"]
