# Lesson DB Module — універсальний Terraform-модуль для баз даних

Модуль [`modules/rds`](modules/rds) створює в AWS одну з двох баз, залежно від прапорця `use_aurora`:

| | `use_aurora = false` | `use_aurora = true` |
|---|---|---|
| Що створюється | Звичайна RDS: один сервер зі своїм диском | Aurora: кластер зі спільним сховищем, writer і, за потреби, readers |
| Ресурси | `aws_db_instance` | `aws_rds_cluster` + `aws_rds_cluster_instance` |
| Parameter group | `aws_db_parameter_group` | `aws_rds_cluster_parameter_group` |
| `multi_az = true` | Резервна копія сервера в іншій зоні | Щонайменше один reader, який замінить writer у разі збою |

В обох випадках також створюються `aws_db_subnet_group` і `aws_security_group`.

## Структура модуля

```
modules/rds/
├── shared.tf      # Вибір engine, базові параметри, subnet group, security group
├── rds.tf         # Звичайна RDS і її parameter group
├── aurora.tf      # Aurora-кластер, writer/readers і parameter group
├── variables.tf
└── outputs.tf
```

Решта проєкту (`s3-backend`, `vpc`, `ecr`, `eks`, `jenkins`, `argo_cd`, `charts/`) — інфраструктура з попередніх завдань.

## Приклад використання

Мінімальний варіант — PostgreSQL на звичайній RDS:

```hcl
module "rds" {
  source = "./modules/rds"

  name                = "my-db"
  vpc_id              = module.vpc.vpc_id
  subnet_ids          = module.vpc.private_subnet_ids
  allowed_cidr_blocks = ["10.0.0.0/16"]
}
```

Aurora PostgreSQL з одним reader і власними параметрами:

```hcl
module "rds" {
  source = "./modules/rds"

  name       = "my-db"
  use_aurora = true
  multi_az   = true

  engine         = "postgres"
  engine_version = "17.7"
  instance_class = "db.r6g.large"

  vpc_id                     = module.vpc.vpc_id
  subnet_ids                 = module.vpc.private_subnet_ids
  allowed_security_group_ids = [aws_security_group.app.id]

  parameters = [
    { name = "max_connections", value = "200", apply_method = "pending-reboot" },
    { name = "work_mem", value = "16384" },
  ]
}
```

Робочий приклад — у [`main.tf`](main.tf). Модуль можна підключити кілька разів, якщо дати кожній базі свій `name`.

## Як змінити базу

| Що змінити | Як |
|---|---|
| RDS → Aurora | `use_aurora = true` |
| PostgreSQL → MySQL (RDS) | `engine = "mysql"`, `engine_version = "8.0.46"` |
| PostgreSQL → MySQL (Aurora) | `engine = "mysql"`, `engine_version = "8.0.mysql_aurora.3.10.1"` |
| Версію | `engine_version`; для нової major-версії ще `allow_major_version_upgrade = true` |
| Клас сервера | `instance_class`, напр. `"db.t3.small"` (для Aurora — від `db.t3.medium`) |
| Відмовостійкість | `multi_az = true` |
| Кількість readers в Aurora | `aurora_replica_count = 2` |
| Параметри СУБД | `parameters = [{ name = "...", value = "..." }]` |

> ⚠️ Зміна `use_aurora` або `engine` **видаляє стару базу і створює нову порожню**. Дані треба переносити окремо.

`engine` завжди `postgres` або `mysql`: назви `aurora-postgresql` і `aurora-mysql` модуль підставляє сам. Family для parameter group (напр. `postgres17`) він визначає з `engine` і `engine_version`.

Доступні версії у вашому регіоні:

```bash
aws rds describe-db-engine-versions --region us-west-2 --engine aurora-postgresql \
  --query 'DBEngineVersions[].EngineVersion' --output text
```

Engine для команди: `postgres`, `mysql`, `aurora-postgresql`, `aurora-mysql`.

## Змінні

### Обов'язкові

| Змінна | Тип | Опис |
|---|---|---|
| `name` | `string` | Ім'я БД або кластера і префікс для решти ресурсів |
| `vpc_id` | `string` | VPC, у якій створити security group |
| `subnet_ids` | `list(string)` | Підмережі для БД, щонайменше у двох зонах доступності |

Також потрібна хоча б одна з `allowed_cidr_blocks` і `allowed_security_group_ids`.

### Тип і розмір БД

| Змінна | Тип | За замовчуванням | Опис |
|---|---|---|---|
| `use_aurora` | `bool` | `false` | `true` — Aurora-кластер, `false` — звичайна RDS |
| `engine` | `string` | `"postgres"` | `postgres` або `mysql` |
| `engine_version` | `string` | `"17.7"` | Повна версія СУБД. Для `mysql` треба задати явно |
| `instance_class` | `string` | `null` | Клас сервера. `null` — `db.t3.micro` для RDS, `db.t3.medium` для Aurora |
| `multi_az` | `bool` | `false` | Відмовостійкість (див. таблицю на початку) |
| `aurora_replica_count` | `number` | `0` | Кількість readers, лише для Aurora |
| `allocated_storage` | `number` | `20` | Диск у ГБ, лише для RDS: сховище Aurora росте саме |

### База і доступ

| Змінна | Тип | За замовчуванням | Опис |
|---|---|---|---|
| `db_name` | `string` | `"app"` | База, яку створити одразу |
| `username` | `string` | `"dbadmin"` | Головний користувач |
| `password` | `string` | `null` | Пароль. `null` — його створює і зберігає AWS Secrets Manager |
| `port` | `number` | `null` | Порт. `null` — 5432 для PostgreSQL, 3306 для MySQL |
| `allowed_cidr_blocks` | `list(string)` | `[]` | Адреси, з яких можна підключатися |
| `allowed_security_group_ids` | `list(string)` | `[]` | Security groups, з яких можна підключатися |

### Параметри, обслуговування, захист

| Змінна | Тип | За замовчуванням | Опис |
|---|---|---|---|
| `parameters` | `list(object)` | `[]` | Параметри СУБД: `name`, `value`, `apply_method` (`immediate` або `pending-reboot`) |
| `backup_retention_period` | `number` | `7` | Скільки днів зберігати бекапи |
| `deletion_protection` | `bool` | `true` | Заборона видалення БД |
| `skip_final_snapshot` | `bool` | `false` | `true` — не робити знімок перед видаленням |
| `apply_immediately` | `bool` | `false` | `true` — застосовувати зміни одразу, а не у вікно обслуговування |
| `allow_major_version_upgrade` | `bool` | `false` | Дозвіл на нову major-версію |
| `tags` | `map(string)` | `{}` | Додаткові теги |

## Виводи

| Вивід | Опис |
|---|---|
| `endpoint`, `port` | Адреса і порт для підключення (в Aurora — writer) |
| `reader_endpoint` | Адреса лише для читання (`null` для RDS) |
| `db_name`, `username` | База і головний користувач |
| `engine`, `engine_version` | Фактичні engine і версія в AWS |
| `master_user_secret_arn` | Секрет з паролем у Secrets Manager (`null`, якщо пароль задано вручну) |
| `security_group_id`, `subnet_group_name`, `parameter_group_name` | Допоміжні ресурси |

## Рішення в модулі

- **Базові параметри.** Для PostgreSQL — `max_connections`, `log_statement`, `work_mem`. У MySQL двох останніх немає, тому там `max_connections`, `slow_query_log`, `sort_buffer_size`.
- **Пароль.** За замовчуванням його генерує AWS і зберігає в Secrets Manager, тож пароля немає ні в коді, ні в стейті. AWS регулярно змінює цей пароль, тому застосунок має читати його із секрету. Пароль, заданий через `password`, потрапляє у стейт.
- **Мережа.** БД не має публічної адреси, порт відкритий лише для вказаних CIDR або security groups.
- **Захист від видалення.** У модулі він увімкнений. У `main.tf` вимкнений, щоб у навчальному середовищі працював `terraform destroy`.
- **Версія.** Автоматичні minor-оновлення вимкнені, щоб версія в AWS не розходилася з кодом.

## Результат перевірки (22.12.2026)

Перевірено в AWS, регіон `us-west-2`:

| Крок | Результат |
|---|---|
| `apply`, `use_aurora = false` | 8 ресурсів, з них 4 — VPC і приватні підмережі. PostgreSQL 17.7 на `db.t3.micro`, статус `available`, без публічного доступу. База створювалась 9 хв |
| `apply`, `use_aurora = true` | `3 added, 0 changed, 2 destroyed`: замінено лише базу та parameter group, мережа не змінилась. Aurora PostgreSQL 17.7, writer на `db.t3.medium` |
| Parameter group в обох варіантах | `max_connections = 100`, `log_statement = ddl`, `work_mem = 8192` |
| `destroy` | Видалено всі 14 ресурсів (разом з S3 і DynamoDB для стейту), зайвого в акаунті не лишилось |

MySQL і `multi_az = true` в AWS не запускались: їх перевірено лише тестами `terraform test` з імітацією провайдера (`mock_provider`).

## Команди

Потрібні Terraform ≥ 1.10 і AWS CLI з доступом до акаунта. Усі команди — з папки `lesson-db-module/`.

### 1. Стейт у S3

Бакет і таблицю для стейту створює цей самий проєкт, тому перший запуск — з локальним стейтом:

```bash
# Токен GitHub потрібен лише модулю jenkins; для запуску самої БД підійде будь-яке значення
export TF_VAR_github_token=unused

sed -i 's/^/# /' backend.tf          # вимкнути S3-бекенд
terraform init
terraform apply -target=module.s3_backend

git checkout backend.tf              # увімкнути S3-бекенд
terraform init -migrate-state
```

### 2. База даних

`-target=module.rds` створює лише БД і потрібну їй частину VPC, без EKS, Jenkins і Argo CD:

```bash
terraform apply -target=module.rds                        # звичайна RDS
terraform apply -target=module.rds -var use_aurora=true   # Aurora (замінить RDS)
```

Перевірка:

```bash
terraform output db_endpoint
terraform output db_engine

aws rds describe-db-instances --region us-west-2 \
  --query "DBInstances[?starts_with(DBInstanceIdentifier, 'lesson-db-module')].[DBInstanceIdentifier,Engine,EngineVersion,DBInstanceClass,DBInstanceStatus]" \
  --output table
```

### 3. Уся інфраструктура (за потреби)

```bash
read -rs TF_VAR_github_token && export TF_VAR_github_token   # справжній токен GitHub

terraform apply -target=module.vpc -target=module.eks        # спершу кластер
terraform apply                                              # решта
```

### 4. Видалення

`destroy` видаляє і бакет зі стейтом, тому спершу стейт треба повернути в локальний файл:

```bash
sed -i 's/^/# /' backend.tf
terraform init -migrate-state
terraform destroy                    # для Aurora: terraform destroy -var use_aurora=true
git checkout backend.tf
```

Після цього для нового запуску почніть з кроку 1.

> Якщо запускали всю інфраструктуру, перед `destroy` видаліть застосунок: `kubectl delete application django-app -n argocd`. Інакше його LoadBalancer лишиться в AWS і заблокує видалення VPC.
