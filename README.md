# Фінальний проєкт: інфраструктура DevOps на AWS

Після `git push` застосунок Django сам оновлюється в кластері: Jenkins збирає образ, Argo CD розгортає його в EKS. Дані лежать в RDS, стан видно в Grafana. Усю інфраструктуру створює Terraform (регіон `us-west-2`).

## Архітектура

```mermaid
flowchart LR
    dev([Розробник]) -->|git push| src[(goit-devops-hw<br/>Django + Jenkinsfile)]
    user([Користувач]) --> lb[LoadBalancer]

    subgraph vpc[VPC, 3 зони доступності]
        lb
        subgraph priv[Приватні підмережі]
            subgraph eks[EKS]
                jenkins[Jenkins + Kaniko]
                argo[Argo CD]
                app[Django<br/>2–6 подів, HPA]
                mon[Prometheus + Grafana]
            end
            rds[(RDS PostgreSQL)]
        end
    end

    src -->|1. pollSCM| jenkins
    jenkins -->|2. образ| ecr[(ECR)]
    jenkins -->|3. новий тег| gitops[(goit-devops-argo<br/>Helm-чарт)]
    gitops -->|4. sync| argo --> app
    ecr -->|5. pull| app
    lb --> app --> rds
    mon -.->|метрики| eks
```

| Репозиторій | Що містить | Хто змінює |
|---|---|---|
| `goit-devops-hw`, гілка `final-project` | Terraform, код Django, Jenkinsfile | розробник |
| [`goit-devops-argo`](https://github.com/Vi-encore/goit-devops-argo), гілка `final-project` | Helm-чарт застосунку | Jenkins (тег образу), розробник (решта) |

GitOps-репозиторій окремий, щоб коміти Jenkins не запускали новий білд. `charts/django-app` тут — початкова версія чарта, яку копіюють у нього один раз.

## Структура

```
├── main.tf                    # провайдери й підключення модулів
├── backend.tf                 # стейт у S3, блокування в DynamoDB
├── variables.tf, outputs.tf
├── terraform.tfvars.example   # налаштування для навчального акаунта
├── tests/                     # terraform test, без AWS
├── modules/
│   ├── s3-backend/            # S3 + DynamoDB для стейту
│   ├── vpc/                   # VPC, підмережі, IGW, NAT, маршрути
│   ├── ecr/                   # реєстр образів
│   ├── eks/                   # кластер, вузли, metrics-server, IRSA, EBS CSI driver
│   ├── rds/                   # RDS або Aurora (перемикач use_aurora)
│   ├── jenkins/               # Jenkins, доступ агентів до ECR
│   ├── argo_cd/               # Argo CD, Application, Secret застосунку
│   └── monitoring/            # Prometheus, Grafana, дашборд застосунку
├── charts/django-app/         # Deployment, Service, ConfigMap, HPA
└── Django/                    # app/, Dockerfile, Jenkinsfile, docker-compose.yaml
```

Відмінності від структури в завданні: модуль Argo CD описаний в `argo_cd.tf` (у завданні файл названо `jenkins.tf`), додано модуль `monitoring`.

## Безпека

| Рівень | Що зроблено |
|---|---|
| Мережа | Вузли й база — у приватних підмережах, назовні виходять через NAT. Публічний лише LoadBalancer застосунку |
| Security groups | До RDS можна підключитися тільки з вузлів кластера |
| Інтерфейси | Jenkins, Argo CD, Grafana — `ClusterIP`, доступ через `port-forward`. Публічну адресу Terraform дозволяє лише зі списком IP |
| IAM | IRSA: окрема роль для EBS CSI driver і окрема для агентів Jenkins (push тільки в один репозиторій ECR) |
| Паролі | Паролі БД, Grafana і `SECRET_KEY` Django генерує Terraform; у Git їх немає. Токен GitHub передається змінною середовища |
| Стейт | Містить паролі, тому бакет зашифрований, версіонований і закритий від публічного доступу |
| Контейнер | Django працює під gunicorn без прав root |

## Два режими: повний і навчальний акаунт

У навчальному акаунті немає права `iam:CreateRole`, тому дві можливості вмикаються змінними:

| Змінна | `true` (за замовчуванням) | `false` (навчальний акаунт) |
|---|---|---|
| `enable_irsa` | Terraform створює OIDC-провайдер і ролі; Kaniko входить в ECR від імені ролі | Kaniko отримує тимчасовий токен ECR на 12 годин; новий дає повторний `terraform apply` |
| `enable_persistence` | EBS CSI driver, диски для Jenkins і Prometheus | Дисків немає: після перезапуску пода зникають історія білдів і метрики. Налаштування Jenkins відновлює JCasC |

### Чому проєкт запущено без IRSA

Правильний спосіб дати подам доступ до AWS — IRSA: под отримує власну IAM-роль через свій ServiceAccount, без ключів і паролів. У коді це реалізовано й увімкнено за замовчуванням:

| Роль | Хто її отримує | Що дозволяє | Де в коді |
|---|---|---|---|
| `…-ebs-csi-role` | контролер EBS CSI driver | створювати й підключати диски EBS | `modules/eks/aws_ebs_csi_driver.tf` |
| `…-jenkins-agent-role` | агенти Jenkins (Kaniko) | push лише в ECR-репозиторій проєкту | `modules/jenkins/jenkins.tf` |

Щоб створити ці ролі, потрібне право `iam:CreateRole`, а в навчальному акаунті його немає. Готових ролей для EBS CSI driver там теж немає. Тому під час запуску:

- кластер і вузли працювали з готовими ролями акаунта `focc-eks-cluster-role` і `focc-eks-managed-node-role`; Terraform їх лише читає, не змінює й не видаляє;
- Kaniko входив в ECR з тимчасовим токеном на 12 годин;
- Jenkins і Prometheus працювали без постійних дисків.

В акаунті з повними правами `terraform.tfvars` не потрібен: ролі, IRSA і диски Terraform створить сам.

Без IAM-ролі EBS CSI driver не запускається: контролер падає з `no EC2 IMDS role found`. Тому Terraform не дозволяє ввімкнути диски без ролі.

## Запуск

Потрібні Terraform ≥ 1.10, AWS CLI v2, kubectl і fine-grained токен GitHub з правом **Contents: Read and write** лише на `goit-devops-argo`.

> ⚠️ EKS, три `t3.medium`, NAT, RDS і LoadBalancer платні, разом приблизно $0.4–0.5 на годину. Після перевірки видаліть усе.

### 1. Підготовка

```bash
git clone -b final-project https://github.com/Vi-encore/goit-devops-hw.git
cd goit-devops-hw
export TF_DATA_DIR=/tmp/tf-final          # для CloudShell: провайдери не вміщаються в домашню папку

cp terraform.tfvars.example terraform.tfvars   # лише для навчального акаунта
read -rs TF_VAR_github_token && export TF_VAR_github_token
```

### 2. Розгортання

Бакет для стейту створює цей самий проєкт, тому перший запуск — з локальним стейтом. Кластер створюється окремо: провайдерам `helm` і `kubernetes` потрібна його адреса.

```bash
sed -i 's/^/# /' backend.tf               # тимчасово вимкнути S3-бекенд
terraform init
terraform apply -target=module.vpc -target=module.eks
terraform apply

git checkout backend.tf                   # перенести стейт у S3
terraform init -migrate-state
```

Якщо другий `apply` зупиниться з `the server has asked for the client to provide credentials`, запустіть його ще раз: Terraform продовжить із того ж місця.

### 3. Стан ресурсів

```bash
aws eks update-kubeconfig --region us-west-2 --name final-project-eks-vm2026
kubectl get all -n jenkins
kubectl get all -n argocd
kubectl get all -n monitoring
kubectl get all -n django
```

### 4. Доступ до інтерфейсів

Логін усюди `admin`. Команди для паролів показує `terraform output`.

| Сервіс | Команда | Адреса |
|---|---|---|
| Jenkins | `kubectl port-forward svc/jenkins 8080:8080 -n jenkins` | http://localhost:8080 |
| Argo CD | `kubectl port-forward svc/argocd-server 8081:443 -n argocd` | https://localhost:8081 (самопідписаний сертифікат) |
| Grafana | `kubectl port-forward svc/grafana 3000:80 -n monitoring` | http://localhost:3000 |
| Prometheus | `kubectl port-forward svc/kube-prometheus-stack-prometheus 9090:9090 -n monitoring` | http://localhost:9090 |

`port-forward` із CloudShell не відкривається в браузері на своєму комп'ютері. Тоді можна тимчасово дати публічні адреси тільки для своєї IP: `ui_service_type` і `ui_allowed_cidrs` у `terraform.tfvars`.

### 5. CI/CD

1. Джоба `django-ci` уже створена, перший білд стартує сам. Етапи: `Prepare` → `Build & push image` → `Update tag in GitOps repo`.
2. Тег образу — `<номер білда>-<коміт>`. Jenkins записує його в `values.yaml` GitOps-репозиторію.
3. Argo CD помічає коміт і оновлює застосунок. До першого білда поди чекають на образ (`ImagePullBackOff`) — це очікувано.
4. Щоб перевірити весь ланцюжок, змініть текст у `Django/app/goit/views.py` і зробіть `git push`.

```bash
kubectl get application django-app -n argocd
eval "$(terraform output -raw app_url_command)"     # адреса застосунку
```

### 6. Моніторинг і автомасштабування

У Grafana є готові дашборди кластера (**Kubernetes / Compute Resources / …**) і власний **Django app: HPA і ресурси**. HPA тримає 2–6 подів із ціллю 70% CPU. Перевірка під навантаженням:

```bash
kubectl create deployment load -n django --image=busybox:1.37 --replicas=3 -- \
  sh -c 'while true; do wget -q -O /dev/null http://django-app-django; done'
kubectl get hpa -n django -w               # кількість подів зростає
kubectl delete deployment load -n django   # за ~5 хв повертається до 2
```

Масштабуються поди, а кількість вузлів стала (3, межі групи 2–4): Cluster Autoscaler потребує ще однієї IAM-ролі.

### 7. Видалення

```bash
kubectl delete application django-app -n argocd    # разом із LoadBalancer застосунку
kubectl get svc -n django                          # має бути порожньо
kubectl delete prometheus --all -n monitoring      # поки працює його оператор
terraform destroy -target=module.argo_cd -target=module.jenkins -target=module.monitoring

sed -i 's/^/# /' backend.tf                        # стейт назад у локальний файл
terraform init -migrate-state
terraform destroy
git checkout backend.tf
```

Prometheus видаляємо окремо, бо Helm може прибрати оператор раніше за об'єкт `Prometheus`. Тоді той лишається з finalizer, який уже нікому зняти, і `destroy` зависає. Якщо це сталося, finalizer можна зняти вручну й повторити `destroy`:

```bash
kubectl patch prometheus kube-prometheus-stack-prometheus -n monitoring --type=merge -p '{"metadata":{"finalizers":null}}'
```

`terraform destroy` видаляє і бакет зі стейтом, і таблицю блокувань, тому наступний запуск знову починається з кроку 2.

## Локальна перевірка

```bash
cd Django && docker compose up --build     # http://localhost
```

```bash
terraform init -backend=false && terraform test
```

`terraform test` перевіряє обидва режими з mock-провайдерами: які ролі й диски створюються, перемикання на Aurora, відмову від небезпечних налаштувань.

## Результат перевірки (23.12.2026)

Проєкт розгорнуто в навчальному акаунті: `enable_irsa = false`, `enable_persistence = false`.

| Крок | Результат |
|---|---|
| `terraform apply` | 21 ресурс (VPC, EKS), потім ще 26 (RDS, ECR, S3, Jenkins, Argo CD, моніторинг). Останній із них, `argo_apps`, створився з повторного `apply` |
| Кластер | 3 вузли `Ready`, по одному в кожній зоні доступності |
| Застосунок | Django працює з RDS PostgreSQL 17.7, в Argo CD `Synced` / `Healthy` |
| `port-forward` | Jenkins, Argo CD і Grafana відповідають `200` |
| CI/CD | `git push` о 16:23:37 → білд #2 сам, тег у GitOps-репозиторії о 16:24:47 → синхронізація Argo CD о 16:27:25 → нова версія на сайті. Разом ~4 хв без ручних дій |
| Автомасштабування | Під навантаженням HPA збільшив кількість подів 2 → 4 → 6, після нього повернув до 2. Перезапусків немає |
| Моніторинг | Дашборди кластера й застосунку показують дані, на них видно роботу HPA |
| `terraform destroy` | Усе видалено. Видалення Prometheus зависло на finalizer; після його зняття `destroy` завершився |

**Не перевірено в кластері:** IRSA, EBS CSI driver і диски, бо в навчальному акаунті немає прав на створення ролей; режим Aurora в цьому проєкті. Їхню конфігурацію перевіряє лише `terraform test`.
