# goit-devops-hw
Repo for DevOps CI/CD training course in Goit

# Мій власний мікросервісний проєкт  
Це репозиторій для навчального проєкту в межах курсу "DevOps CI/CD".  

## Lesson DB Module — Terraform-модуль для баз даних

Універсальний модуль `rds`: звичайна RDS або Aurora-кластер за прапорцем `use_aurora` — у папці [`lesson-db-module/`](lesson-db-module/), документація: [lesson-db-module/README.md](lesson-db-module/README.md).

## Lesson 8-9 — CI/CD: Jenkins + Argo CD

Jenkins (Kaniko → ECR → тег у GitOps-репозиторії) і Argo CD (автосинхронізація Helm-чарта) в EKS, усе встановлює Terraform — у папці [`lesson-8-9/`](lesson-8-9/), документація зі схемою CI/CD: [lesson-8-9/README.md](lesson-8-9/README.md).

## Lesson 7 — Kubernetes (EKS) + Helm

EKS-кластер у VPC з ДЗ5, образ Django з ДЗ4 в ECR і Helm-чарт (Deployment, Service LoadBalancer, HPA, ConfigMap) — у папці [`lesson-7/`](lesson-7/), документація: [lesson-7/README.md](lesson-7/README.md).

## Lesson 5 — IaC (Terraform)

Terraform-модулі для AWS (S3 + DynamoDB для стейту, VPC, ECR) — у папці [`lesson-5/`](lesson-5/), документація: [lesson-5/README.md](lesson-5/README.md).

## Lesson 4 — Django + PostgreSQL + Nginx у Docker

| Сервіс  | Образ                   | Призначення                                       |
|---------|-------------------------|---------------------------------------------------|
| `web`   | збирається з `django/`  | Django-застосунок `goit` (порт 8000 у мережі Docker, ім'я `django`) |
| `db`    | `postgres:16-alpine`    | база даних, дані зберігаються в томі `postgres_data` |
| `nginx` | `nginx:alpine`          | приймає запити на порту 80 і проксює їх у Django  |

```
.
├── django/
│   ├── Dockerfile          # Python 3.12, залежності з requirements.txt, runserver
│   ├── requirements.txt    # Django 5.2, psycopg2-binary
│   ├── manage.py
│   └── goit/               # проєкт Django (settings.py з налаштуваннями PostgreSQL)
├── nginx/
│   └── nginx.conf
├── docker-compose.yml
└── .env.example
```

### Запуск

```bash
git clone -b lesson-4 https://github.com/Vi-encore/goit-devops-hw.git
cd goit-devops-hw
cp .env.example .env        # необов'язково: без .env беруться ті самі значення
docker compose up -d --build
```

> З Docker Compose v2 команда пишеться через пробіл (`docker compose`). Зі старим окремим `docker-compose` — `docker-compose up -d`.

### Перевірка

- `docker compose ps` — усі три сервіси `running`, `db` — `healthy`.
- http://localhost — сторінка показує, що Django працює через Nginx і є підключення до PostgreSQL (з версією сервера).
- `docker compose logs web` — у логах видно міграції (`Applying ... OK`), тобто Django створив таблиці в PostgreSQL.
- Адмінка: `docker compose exec web python manage.py createsuperuser`, потім http://localhost/admin.

### Зупинка

```bash
docker compose down        # зупинити й видалити контейнери (дані БД лишаються в томі)
docker compose down -v     # те саме + видалити том з даними БД
```
