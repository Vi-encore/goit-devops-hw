from django.db import connection
from django.http import HttpResponse


def index(request):
    """Сторінка перевірки: чи працює підключення до PostgreSQL."""
    try:
        with connection.cursor() as cursor:
            cursor.execute('SELECT version()')
            db_version = cursor.fetchone()[0].split(' on ')[0]
        db_line = f'✅ Підключення до PostgreSQL є: {db_version}'
        status = 200
    except Exception as exc:
        db_line = f'❌ Немає підключення до PostgreSQL: {exc}'
        status = 500

    html = f"""<!DOCTYPE html>
<html lang="uk">
<head><meta charset="utf-8"><title>GoIT · Django + PostgreSQL</title></head>
<body style="font-family: sans-serif; margin: 3rem;">
  <h1>Django + PostgreSQL</h1>
  <p>✅ Django працює</p>
  <p>{db_line}</p>
  <p>🗄️ База даних: Amazon RDS</p>
  <p>🚀 Розгорнуто через CI/CD: Jenkins → ECR → Argo CD</p>
</body>
</html>"""
    return HttpResponse(html, status=status)
