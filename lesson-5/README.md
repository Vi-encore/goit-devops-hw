# Lesson 5 — IaC (Terraform)

Terraform-проєкт, що розгортає в AWS (регіон `us-west-2`):

- **S3-бакет + DynamoDB-таблицю** для віддаленого зберігання й блокування стейту Terraform;
- **VPC** з 3 публічними та 3 приватними підмережами, Internet Gateway, NAT Gateway і таблицями маршрутів;
- **ECR-репозиторій** для Docker-образів з автоматичним скануванням.

## Структура проєкту

```
lesson-5/
├── main.tf                  # Провайдер AWS і підключення модулів
├── backend.tf               # Бекенд для стейтів (S3 + DynamoDB)
├── outputs.tf               # Загальні виводи з усіх модулів
├── modules/
│   ├── s3-backend/          # S3-бакет і DynamoDB-таблиця для стейтів
│   │   ├── s3.tf
│   │   ├── dynamodb.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   ├── vpc/                 # Мережа
│   │   ├── vpc.tf           # VPC, підмережі, Internet Gateway
│   │   ├── routes.tf        # NAT Gateway і таблиці маршрутів
│   │   ├── variables.tf
│   │   └── outputs.tf
│   └── ecr/                 # Репозиторій Docker-образів
│       ├── ecr.tf
│       ├── variables.tf
│       └── outputs.tf
└── README.md
```

## Модулі

### `s3-backend`

| Ресурс | Призначення |
|---|---|
| `aws_s3_bucket` | Бакет для файлів стейту. `force_destroy = true` — щоб `destroy` міг видалити його разом з усіма версіями |
| `aws_s3_bucket_versioning` | Версіювання — історія всіх стейтів, можна відкотитися |
| `aws_s3_bucket_server_side_encryption_configuration` | Шифрування AES256 |
| `aws_s3_bucket_public_access_block` | Закриває будь-який публічний доступ |
| `aws_dynamodb_table` | Таблиця блокувань (ключ `LockID`, оплата за запит) — не дає двом людям одночасно змінювати інфраструктуру |

Змінні: `bucket_name`, `table_name`.
Виводи: `s3_bucket_name`, `s3_bucket_url`, `dynamodb_table_name`.

### `vpc`

| Ресурс | Призначення |
|---|---|
| `aws_vpc` | Мережа `10.0.0.0/16` з увімкненим DNS |
| `aws_subnet.public` ×3 | Публічні підмережі `10.0.1-3.0/24` у зонах `us-west-2a/b/c` |
| `aws_subnet.private` ×3 | Приватні підмережі `10.0.4-6.0/24` у тих самих зонах |
| `aws_internet_gateway` | Вихід в інтернет для публічних підмереж |
| `aws_eip` + `aws_nat_gateway` | NAT у першій публічній підмережі: дає приватним підмережам вихід в інтернет, але не пускає трафік ззовні |
| `aws_route_table.public` | `0.0.0.0/0 → Internet Gateway`, прив'язана до 3 публічних підмереж |
| `aws_route_table.private` | `0.0.0.0/0 → NAT Gateway`, прив'язана до 3 приватних підмереж |

Використано **один NAT Gateway** на всі приватні підмережі — це дешевше. Для продакшну зазвичай ставлять по NAT у кожній зоні, щоб падіння однієї зони не відрізало інтернет іншим.

Змінні: `vpc_cidr_block`, `public_subnets`, `private_subnets`, `availability_zones`, `vpc_name`.
Виводи: `vpc_id`, `public_subnet_ids`, `private_subnet_ids`, `internet_gateway_id`, `nat_gateway_id`.

### `ecr`

| Ресурс | Призначення |
|---|---|
| `aws_ecr_repository` | Репозиторій з `scan_on_push` (сканування вразливостей після кожного push), шифруванням AES256 і `force_delete = true` |
| `aws_ecr_repository_policy` | Політика доступу: push і pull дозволені лише користувачам поточного AWS-акаунта |

Змінні: `ecr_name`, `scan_on_push`.
Виводи: `repository_url`, `repository_arn`.

## Вимоги

- Terraform `>= 1.10`
- Облікові дані AWS з правами на S3, DynamoDB, EC2 (VPC) та ECR.
  Проєкт запускався в **AWS CloudShell**, який використовує сесію консолі, тому ключі доступу не потрібні.

## Команди

Усі команди виконуються з папки `lesson-5`:

```bash
terraform init
terraform plan
terraform apply
terraform destroy
```

| Команда | Що робить |
|---|---|
| `terraform init` | Ініціалізує проєкт: завантажує провайдер AWS, підключає модулі з `modules/` і налаштовує бекенд для стейту |
| `terraform plan` | Порівнює код з реальною інфраструктурою і показує, що буде створено, змінено або видалено. Нічого не змінює |
| `terraform apply` | Показує план і після підтвердження (`yes`) створює або змінює ресурси в AWS |
| `terraform destroy` | Показує список ресурсів на видалення і після підтвердження (`yes`) видаляє всі ресурси проєкту |

Додатково:

| Команда | Що робить |
|---|---|
| `terraform validate` | Перевіряє синтаксис і зв'язки між модулями |
| `terraform fmt -recursive` | Форматує код за стандартом Terraform |
| `terraform output` | Виводить значення з `outputs.tf` (URL бакета, ID VPC, URL ECR тощо) |
| `terraform init -migrate-state` | Переносить стейт між бекендами (локальний ↔ S3) |

Оскільки бакет для стейту створює сам цей проєкт, перший запуск і видалення мають свій порядок — див. нижче.

## Запуск

### Перший запуск (бутстрап бекенду)

Бакет і таблицю для стейту створює сам цей проєкт, тож поки їх немає, бекенд S3 не працюватиме.
Тому спочатку стейт зберігається локально, а потім переноситься в S3:

1. Закоментувати блок у `backend.tf`:
   ```bash
   sed -i 's/^/# /' backend.tf
   ```
2. Створити ресурси з локальним стейтом:
   ```bash
   terraform init
   terraform plan
   terraform apply
   ```
3. Повернути `backend.tf` і перенести стейт у S3 (на питання відповісти `yes`):
   ```bash
   git checkout backend.tf
   terraform init -migrate-state
   ```
4. Перевірити, що стейт тепер у бакеті, і за бажанням видалити локальні файли `terraform.tfstate*`:
   ```bash
   aws s3 ls s3://goit-devops-tfstate-vm2026/lesson-5/
   ```

### Наступні запуски

```bash
terraform init      # завантажує провайдери й підключається до бекенду S3
terraform plan      # показує, що буде змінено
terraform apply     # застосовує зміни
terraform output    # виводить значення outputs
```

### Видалення інфраструктури

`terraform destroy` видаляє в тому числі бакет і таблицю, де лежить стейт.
Тому спершу стейт повертається локально:

1. Закоментувати блок у `backend.tf` і перенести стейт із S3 назад у локальний файл (відповісти `yes`):
   ```bash
   sed -i 's/^/# /' backend.tf
   terraform init -migrate-state
   ```
2. Видалити всі ресурси (відповісти `yes`):
   ```bash
   terraform destroy
   ```
3. Повернути `backend.tf` і прибрати локальний стейт:
   ```bash
   git checkout backend.tf
   rm -f terraform.tfstate terraform.tfstate.backup
   ```

Щоб розгорнути проєкт знову, повторіть кроки з розділу «Перший запуск».

> ⚠️ NAT Gateway та Elastic IP платні (близько $1–1.5 на добу). Видаляйте ресурси одразу після перевірки.
