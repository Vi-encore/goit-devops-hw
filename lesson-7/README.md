# Lesson 7 — Kubernetes (EKS) + Helm

Terraform-проєкт і Helm-чарт, що розгортають у AWS (регіон `us-west-2`):

- **VPC** з ДЗ5 (3 публічні + 3 приватні підмережі, NAT) — з тегами для Kubernetes;
- **ECR-репозиторій** для Docker-образу Django з ДЗ4;
- **EKS-кластер** у цій VPC: керована група з 2 вузлів `t3.small` у приватних підмережах + аддон `metrics-server` (IAM-ролі — готові ролі навчального акаунта, див. нижче);
- **Helm-чарт `django-app`**: Deployment, Service `LoadBalancer`, HPA (2–6 подів при CPU > 70%), ConfigMap зі змінними з ДЗ4, а також Secret і PostgreSQL.

## Структура проєкту

```
lesson-7/
├── main.tf                  # Провайдер AWS і підключення модулів
├── backend.tf               # Бекенд для стейтів (S3 + DynamoDB)
├── outputs.tf               # Загальні виводи з усіх модулів
├── modules/
│   ├── s3-backend/          # S3-бакет і DynamoDB-таблиця для стейтів (з ДЗ5)
│   ├── vpc/                 # Мережа (з ДЗ5) + теги підмереж для LoadBalancer
│   ├── ecr/                 # Репозиторій Docker-образів (з ДЗ5)
│   └── eks/                 # Kubernetes-кластер
│       ├── eks.tf
│       ├── variables.tf
│       └── outputs.tf
├── charts/
│   └── django-app/
│       ├── Chart.yaml
│       ├── values.yaml      # Образ, сервіс, змінні середовища, autoscaler
│       └── templates/
│           ├── deployment.yaml   # Django з ECR, змінні через envFrom
│           ├── service.yaml      # LoadBalancer — публічна адреса
│           ├── configmap.yaml    # Змінні середовища з ДЗ4
│           ├── hpa.yaml          # Автомасштабування 2–6 подів
│           ├── secret.yaml       # Паролі (додатково до завдання)
│           └── postgres.yaml     # PostgreSQL для Django (додатково)
└── README.md
```

Код Django-застосунку — у папці [`django/`](../django/) у корені репозиторію (з ДЗ4).

## Модуль `eks`

Модуль підтримує два режими (змінна `auto_mode`) і два способи отримати IAM-ролі (створити або взяти готові).

| Ресурс | Призначення |
|---|---|
| `aws_iam_role.cluster` + політики | Роль, від імені якої EKS керує ресурсами AWS. Створюється, лише якщо не задано `existing_cluster_role_name` |
| `aws_iam_role.node` + політики | Роль EC2-вузлів. Створюється, лише якщо не задано `existing_node_role_name` |
| `data "aws_iam_role"` | Читає готову роль за іменем — Terraform нею не керує і під час `destroy` не видаляє |
| `aws_eks_cluster` | Control plane Kubernetes у приватних підмережах. API доступний ззовні (для `kubectl`); хто створив кластер — одразу адміністратор (access entries). В Auto Mode увімкнені `compute_config`, `elastic_load_balancing`, `block_storage` |
| `aws_eks_node_group` | Лише без Auto Mode: керована група вузлів (`t3.small`, 2–3 шт.) |
| `aws_eks_addon` `metrics-server` | Збирає метрики CPU/пам'яті подів — без нього HPA не працює |

Політики ролей залежно від режиму:

| Роль | `auto_mode = false` | `auto_mode = true` |
|---|---|---|
| Кластер | `AmazonEKSClusterPolicy` | + `AmazonEKSComputePolicy`, `AmazonEKSBlockStoragePolicy`, `AmazonEKSLoadBalancingPolicy`, `AmazonEKSNetworkingPolicy` |
| Вузли | `AmazonEKSWorkerNodePolicy`, `AmazonEKS_CNI_Policy`, `AmazonEC2ContainerRegistryReadOnly` | `AmazonEKSWorkerNodeMinimalPolicy`, `AmazonEC2ContainerRegistryPullOnly` |

Змінні: `cluster_name`, `cluster_version` (за замовчуванням — актуальна версія EKS), `subnet_ids`, `auto_mode`, `existing_cluster_role_name`, `existing_node_role_name`; для звичайного режиму — `node_subnet_ids`, `node_instance_type`, `node_desired_size`, `node_min_size`, `node_max_size`.
Виводи: `cluster_name`, `cluster_endpoint`, `cluster_version`, `auto_mode`, `node_group_name`, `cluster_role_arn`, `node_role_arn`.

### Чому готові ролі і чому не Auto Mode

Проєкт розгортається в **спільному навчальному AWS-акаунті**, де мій IAM-користувач **не має права `iam:CreateRole`**: перший `terraform apply` упав з `AccessDenied` на створенні ролей кластера й вузлів. Без IAM-ролей EKS-кластер створити неможливо, тому модуль навчився брати **готові ролі** акаунта (`existing_cluster_role_name`, `existing_node_role_name`) — для цього потрібні лише `iam:GetRole` та `iam:PassRole`. Готові ролі підключаються через `data "aws_iam_role"`: Terraform їх лише читає, не змінює і під час `destroy` не видаляє.

Хронологія рішення:

1. **Спроба 1 — власні ролі:** `AccessDenied: iam:CreateRole`.
2. **Спроба 2 — EKS Auto Mode** з ролями `focc-eks-cluster-role` / `focc-eks-node-role` (ця роль вузлів налаштована під Auto Mode: `AmazonEKSWorkerNodeMinimalPolicy` без `AmazonEKS_CNI_Policy`). Кластер створився, але вузли не з'явилися: NodeClass повідомив `InstanceProfileReady=False, Reason: InstanceProfileCreationFailed`. В Auto Mode instance profile для вузлів створює сам EKS від імені ролі кластера, а на ній стоїть **permissions boundary** `Foundations-of-Cloud-Computing-lab-scope`, яка цього не дозволяє.
3. **Рішення — звичайна керована група вузлів** (`auto_mode = false`) з роллю вузлів `focc-eks-managed-node-role` (`AmazonEKSWorkerNodePolicy`, `AmazonEKS_CNI_Policy`, `AmazonEC2ContainerRegistryPullOnly`). Тут instance profile створює службова роль `AWSServiceRoleForAmazonEKSNodegroup`, тож обмеження ролі кластера не заважає.

Режим Auto Mode залишився в модулі (`auto_mode = true`) — для акаунтів, де роль кластера може створювати instance profile.

**Зміни в модулі `vpc`:** підмережі отримали теги `kubernetes.io/role/elb` (публічні), `kubernetes.io/role/internal-elb` (приватні) і `kubernetes.io/cluster/<ім'я кластера>`. За ними Kubernetes знаходить, у яких підмережах створювати LoadBalancer.

## Модуль `ecr`

Без змін з ДЗ5: репозиторій `lesson-7-ecr-vm2026` зі скануванням образів під час push, шифруванням AES256 і політикою push/pull для свого акаунта. `force_delete = true` — `terraform destroy` видаляє його разом з образами.

## Helm-чарт `django-app`

| Шаблон | Що створює |
|---|---|
| `configmap.yaml` | `<release>-config`: змінні з `values.yaml → config` (`DJANGO_DEBUG`, `DJANGO_ALLOWED_HOSTS`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER`) + `POSTGRES_HOST` = ім'я Service бази |
| `secret.yaml` | `<release>-secret`: `POSTGRES_PASSWORD`, `DJANGO_SECRET_KEY` — паролі не зберігаються в ConfigMap |
| `deployment.yaml` | `<release>-django`: образ з ECR, усі змінні через `envFrom` (ConfigMap + Secret), `readinessProbe`, `resources.requests.cpu` для HPA. Init-контейнер чекає готовності PostgreSQL |
| `service.yaml` | `<release>-django` типу `LoadBalancer`: порт 80 → 8000 контейнера. Балансувальник створює вбудований контролер AWS у публічних підмережах (за тегом `kubernetes.io/role/elb`). Для EKS Auto Mode у `values.yaml` є закоментовані `loadBalancerClass` і анотація `internet-facing` |
| `hpa.yaml` | `autoscaling/v2`: від 2 до 6 подів, ціль — 70% CPU від `requests` |
| `postgres.yaml` | PostgreSQL 16 (Deployment + Service `ClusterIP`), бере ті самі змінні з ConfigMap і Secret. Дані в `emptyDir` — для навчального проєкту |

Змінні середовища з ДЗ4 (`docker-compose.yml`) розподілені так:

| Змінна | Де | Значення в кластері |
|---|---|---|
| `DJANGO_DEBUG` | ConfigMap | `0` |
| `DJANGO_ALLOWED_HOSTS` | ConfigMap | `*` (адреса LoadBalancer наперед невідома) |
| `POSTGRES_HOST` | ConfigMap | `<release>-postgres` |
| `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER` | ConfigMap | `5432`, `goit`, `goit` |
| `POSTGRES_PASSWORD`, `DJANGO_SECRET_KEY` | Secret | задаються через `--set` |

## Команди

Усе виконується в **AWS CloudShell** (там уже є AWS CLI, Docker і доступ до акаунта).

### 0. Підготовка (один раз)

```bash
# Terraform (якщо ще не встановлений) — див. README lesson-5
# Провайдер AWS не вміщується в домашню папку CloudShell (1 ГБ)
export TF_DATA_DIR=/tmp/tf-lesson7

# Helm
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | HELM_INSTALL_DIR=~/bin USE_SUDO=false bash
helm version
kubectl version --client

git clone -b lesson-7 https://github.com/Vi-encore/goit-devops-hw.git
cd goit-devops-hw/lesson-7
```

### 1. Інфраструктура: Terraform

Бакет для стейту створює цей самий проєкт, тому перший запуск — з локальним стейтом:

```bash
sed -i 's/^/# /' backend.tf     # тимчасово вимкнути S3-бекенд
terraform init
terraform plan
terraform apply                 # ~15 хв: найдовше створюється EKS

git checkout backend.tf         # повернути бекенд
terraform init -migrate-state   # перенести стейт у S3 (відповісти yes)
terraform plan                  # No changes
```

| Команда | Що робить |
|---|---|
| `terraform init` | Завантажує провайдер AWS, підключає модулі й бекенд |
| `terraform plan` | Показує, що буде створено / змінено |
| `terraform apply` | Створює ресурси |
| `terraform output` | Виводить ім'я кластера, URL ECR тощо |
| `terraform destroy` | Видаляє всі ресурси |

### 2. Доступ до кластера: kubectl

```bash
aws eks update-kubeconfig --region us-west-2 --name lesson-7-eks-vm2026
kubectl get nodes               # 2 вузли в статусі Ready
kubectl top nodes               # metrics-server працює
```

### 3. Образ Django → ECR

```bash
ECR_URL=$(terraform output -raw ecr_repository_url)

# Логін Docker у ECR (пароль дає AWS CLI)
aws ecr get-login-password --region us-west-2 \
  | docker login --username AWS --password-stdin "${ECR_URL%%/*}"

docker build -t "$ECR_URL:v1" ../django
docker push "$ECR_URL:v1"

aws ecr describe-images --repository-name lesson-7-ecr-vm2026 --region us-west-2
```

### 4. Розгортання: Helm

```bash
helm lint ./charts/django-app --set image.repository="$ECR_URL"

helm install django-app ./charts/django-app \
  --set image.repository="$ECR_URL" \
  --set secrets.POSTGRES_PASSWORD='<свій пароль>' \
  --set secrets.DJANGO_SECRET_KEY='<свій ключ>'

helm list
```

| Команда | Що робить |
|---|---|
| `helm lint` | Перевіряє чарт на помилки |
| `helm template ... ` | Показує готові YAML-маніфести, нічого не встановлюючи |
| `helm install` | Встановлює чарт (створює реліз) |
| `helm upgrade` | Оновлює реліз після змін у чарті / values |
| `helm uninstall` | Видаляє реліз і всі його ресурси |

### 5. Перевірка

```bash
kubectl get pods,svc,hpa,configmap
kubectl describe configmap django-app-config
# Змінні з ConfigMap у поді (лише вони — без паролів і ключів із Secret)
kubectl exec deploy/django-app-django -c django -- env \
  | grep -E '^(DJANGO_DEBUG|DJANGO_ALLOWED_HOSTS|POSTGRES_HOST|POSTGRES_PORT|POSTGRES_DB|POSTGRES_USER)='
kubectl get svc django-app-django   # EXTERNAL-IP — DNS-ім'я балансувальника (…elb.amazonaws.com)
```

Через 2–5 хв (поки балансувальник стане активним) відкрити в браузері `http://<EXTERNAL-IP>` — сторінка показує, що Django працює і є підключення до PostgreSQL.

### 6. Перевірка HPA (навантаження)

```bash
# Под, який безперервно шле запити до Django
kubectl run load-generator --image=busybox:1.36 --restart=Never -- \
  /bin/sh -c "while true; do wget -q -O- http://django-app-django > /dev/null; done"

kubectl get hpa django-app-django --watch   # TARGETS > 70% → REPLICAS росте до 6
kubectl get pods

kubectl delete pod load-generator           # прибрати навантаження → за ~5 хв знову 2 поди
```

### 7. Видалення

Спершу Helm — він видаляє LoadBalancer, інакше той не дасть видалити VPC:

```bash
helm uninstall django-app

sed -i 's/^/# /' backend.tf
terraform init -migrate-state   # стейт назад у локальний файл (yes)
terraform destroy
git checkout backend.tf
rm -f terraform.tfstate*
```

> ⚠️ EKS (~$0.10/год), вузли, NAT Gateway і LoadBalancer платні — видаляйте все одразу після перевірки.
