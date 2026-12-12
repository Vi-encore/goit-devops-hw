# Lesson 8-9 — CI/CD: Jenkins + Helm + Terraform + Argo CD

Повний CI/CD-процес для Django-застосунку з ДЗ4. Усе встановлює Terraform в AWS (регіон `us-west-2`):

- **VPC, ECR, EKS** — з ДЗ7 (вузли збільшені до `t3.medium`, додано модуль EBS CSI driver — у цьому акаунті вимкнений, див. обмеження);
- **Jenkins** (Helm-чарт через Terraform) — CI: збирає образ Kaniko, пушить в ECR, оновлює тег у GitOps-репозиторії;
- **Argo CD** (Helm-чарт через Terraform) — CD: стежить за GitOps-репозиторієм і сам синхронізує застосунок у кластері.

Після `terraform apply` нічого не треба налаштовувати вручну: джоба Jenkins, креденшели, Argo CD Application створюються з коду.

## Схема CI/CD

```mermaid
flowchart LR
    dev([Розробник]) -->|git push| app["GitHub: goit-devops-hw<br/>гілка lesson-8-9<br/>django/ + Jenkinsfile"]

    subgraph EKS["EKS-кластер"]
        subgraph jenkins["namespace jenkins"]
            J[Jenkins controller] -->|створює под-агент| A["Агент: kaniko + git"]
        end
        subgraph argocd["namespace argocd"]
            AR[Argo CD]
        end
        subgraph django["namespace django"]
            D["django-app<br/>Deployment, Service, HPA, PostgreSQL"]
        end
    end

    app -->|pollSCM кожні 5 хв або Build Now| J
    A -->|1. docker build + push vN| ECR[(Amazon ECR)]
    A -->|2. image.tag = vN, git push main| gitops["GitHub: goit-devops-argo<br/>charts/django-app"]
    gitops -->|3. Argo CD помічає новий коміт| AR
    AR -->|4. helm sync| D
    ECR -->|pull образу vN| D
```

1. Jenkins бере код із гілки `lesson-8-9` і запускає `Jenkinsfile` у поді-агенті.
2. **Kaniko** збирає образ із `django/Dockerfile` і пушить його в ECR з тегом `v<номер білда>`.
3. Контейнер **git** клонує GitOps-репозиторій, міняє `image.tag` у `charts/django-app/values.yaml` і пушить коміт у `main`.
4. **Argo CD** (перевіряє Git кожні ~3 хв) бачить новий коміт і розгортає чарт з новим тегом. Поди перезапускаються з новим образом.

## Структура проєкту

```
lesson-8-9/
├── main.tf                  # Провайдери (aws, helm, kubernetes) і підключення модулів
├── backend.tf               # Бекенд для стейтів (S3 + DynamoDB)
├── variables.tf             # Репозиторії, логін і токен GitHub
├── outputs.tf               # Загальні виводи (адреси Jenkins і Argo CD, команди для паролів)
├── Jenkinsfile              # Pipeline: Kaniko -> ECR -> тег у GitOps-репозиторії
├── modules/
│   ├── s3-backend/          # S3 + DynamoDB для стейтів (з ДЗ5)
│   ├── vpc/                 # Мережа (з ДЗ7)
│   ├── ecr/                 # Репозиторій образів (з ДЗ5)
│   ├── eks/                 # Кластер (з ДЗ7)
│   │   ├── eks.tf
│   │   ├── aws_ebs_csi_driver.tf   # Аддон EBS CSI driver (вмикається, коли задано IAM-роль)
│   │   ├── variables.tf
│   │   └── outputs.tf
│   ├── jenkins/             # Helm-установка Jenkins
│   │   ├── jenkins.tf       # Namespace, секрети (ECR, GitHub), helm_release
│   │   ├── variables.tf
│   │   ├── providers.tf     # required_providers
│   │   ├── values.yaml      # Конфігурація Jenkins: JCasC, джоба, плагіни
│   │   └── outputs.tf       # URL, команда для пароля admin
│   └── argo_cd/             # Helm-установка Argo CD
│       ├── argo_cd.tf       # helm_release Argo CD + helm_release з чарта charts/
│       ├── variables.tf
│       ├── providers.tf     # required_providers
│       ├── values.yaml      # Кастомна конфігурація Argo CD
│       ├── outputs.tf       # URL, команда для пароля admin
│       └── charts/          # Чарт, що створює Applications і Repositories
│           ├── Chart.yaml
│           ├── values.yaml
│           └── templates/
│               ├── application.yaml
│               └── repository.yaml
├── charts/
│   └── django-app/          # Чарт застосунку (з ДЗ7) — його копія живе в GitOps-репозиторії
└── README.md
```

Код Django — у папці [`django/`](../django/) у корені репозиторію (з ДЗ4). Гілку `lesson-8-9` створено від `lesson-7`.

## Два репозиторії

| Репозиторій | Що в ньому | Хто з ним працює |
|---|---|---|
| [`goit-devops-hw`](https://github.com/Vi-encore/goit-devops-hw/tree/lesson-8-9), гілка `lesson-8-9` | Terraform, `Jenkinsfile`, код Django | Jenkins читає (публічний, без пароля) |
| [`goit-devops-argo`](https://github.com/Vi-encore/goit-devops-argo), гілка `main` | Лише `charts/django-app` | Jenkins пушить новий тег, Argo CD читає |

**Чому окремий GitOps-репозиторій.** Завдання вимагає оновлювати `values.yaml` «іншого репозиторію» і пушити в `main`. До того ж так розділені код і стан кластера: в основному репозиторії немає автокомітів від Jenkins, а коміти в GitOps-репозиторії дають чисту історію розгортань («який тег коли розгорнуто»). Також Jenkins не запускає сам себе по колу: він пушить не в той репозиторій, за яким стежить.

## Модуль `jenkins`

| Ресурс | Призначення |
|---|---|
| `kubernetes_namespace_v1` | Namespace `jenkins` |
| `kubernetes_secret_v1.ecr_docker_config` | `config.json` для Kaniko з токеном ECR (див. «Обмеження акаунта») |
| `kubernetes_secret_v1.github_credentials` | Логін і токен GitHub. Jenkins читає їх через JCasC — у коді та `values.yaml` токена немає |
| `helm_release.jenkins` | Чарт `jenkins/jenkins`. `values.yaml` — шаблон Terraform: у нього підставляються URL ECR і репозиторіїв |
| `data.kubernetes_service_v1` | Адреса LoadBalancer для виводу `jenkins_url` |

Що налаштовано у `values.yaml`:

- **Service `LoadBalancer`** — Jenkins доступний ззовні на порту 80.
- **Плагін `job-dsl`** понад стандартні (`kubernetes`, `workflow-aggregator`, `git`, `configuration-as-code`).
- **JCasC (Jenkins Configuration as Code):**
  - креденшел `github-token` (username + password з Kubernetes Secret);
  - pipeline-джоба `django-ci`: Jenkinsfile береться з `lesson-8-9/Jenkinsfile` гілки `lesson-8-9`. Параметри `ECR_REPOSITORY`, `GITOPS_REPO_URL`, `GITOPS_BRANCH`, `CHART_PATH` отримують значення за замовчуванням з Terraform. Тригер `pollSCM` раз на 5 хв перевіряє, чи є нові коміти (перший білд він запускає одразу після створення джоби).
- **Kubernetes agent:** чарт налаштовує Kubernetes cloud, тож кожен білд — окремий под у namespace `jenkins`. Сам под описаний у `Jenkinsfile`: `jnlp` (додає Jenkins) + `kaniko` + `git`.

### `Jenkinsfile`

| Етап | Контейнер | Що робить |
|---|---|---|
| (checkout) | `jnlp` | Клонує гілку `lesson-8-9` у workspace |
| `Build & push image` | `kaniko` (`executor:v1.23.2-debug`) | Збирає `django/Dockerfile` і пушить `ECR_REPOSITORY:v<BUILD_NUMBER>`. Kaniko не потребує Docker-демона, тому працює всередині пода |
| `Update tag in GitOps repo` | `git` (`alpine/git`) | Клонує GitOps-репозиторій з токеном, `sed` міняє рядок `  tag:` у `values.yaml`, `git commit` + `git push` у `main`. Якщо тег уже такий самий — нічого не пушить |

## Модуль `argo_cd`

| Ресурс | Призначення |
|---|---|
| `helm_release.argo_cd` | Чарт `argo/argo-cd` у namespace `argocd`. Встановлює й CRD `Application` |
| `helm_release.argo_apps` | Власний чарт `charts/`: Repository і Application. Списки передає Terraform (`yamlencode`), у `charts/values.yaml` — приклад структури |
| `data.kubernetes_service_v1` | Адреса LoadBalancer для виводу `argocd_url` |

`values.yaml` Argo CD: сервер за `LoadBalancer` і по HTTP (`server.insecure`), вимкнені `dex` і `notifications` — для ДЗ вони не потрібні, а подів на вузлах менше.

Application `django-app`:

- **source:** GitOps-репозиторій, `main`, шлях `charts/django-app`;
- **helm.parameters:** `image.repository` = URL ECR. Terraform передає його в Application, тож адреса ECR (з ID акаунта) не лежить у публічному Git;
- **destination:** той самий кластер, namespace `django` (`CreateNamespace=true`);
- **syncPolicy.automated:** `prune` (прибрали з Git — видаляється з кластера) і `selfHeal` (ручні зміни в кластері повертаються до стану з Git);
- **finalizer** `resources-finalizer.argocd.argoproj.io`: видалення Application видаляє і ресурси застосунку, зокрема його LoadBalancer.

## Інші зміни відносно ДЗ7

| Що | Чому |
|---|---|
| Вузли `t3.medium` × 3 (було `t3.small` × 2) | На t3.small вміщається до 11 подів і 2 ГБ пам'яті. Тепер у кластері системні поди (~10), Argo CD (5), Jenkins (контролер + агент з Kaniko, якому потрібно ~1 ГБ) і застосунок з HPA до 6 подів. t3.medium: до 17 подів і 4 ГБ на вузол |
| `aws_ebs_csi_driver.tf` | Аддон `aws-ebs-csi-driver` за структурою завдання. Встановлюється, лише коли задано `ebs_csi_role_arn` (див. обмеження нижче) |
| Провайдери `helm` і `kubernetes` у кореневому `main.tf` | Авторизація через `aws eks get-token`: токен береться щоразу, тож не протухає під час довгого apply. У модулях лише `required_providers`: модуль із власним блоком `provider` не можна підключати з `depends_on`, а модулям треба чекати на кластер |
| Тег у чарті `v0` | Образу з таким тегом немає: до першого білда поди застосунку в `ImagePullBackOff`. Білд №1 пушить `v1` і міняє тег, після чого Argo CD розгортає робочу версію. Добре видно, що розгортання робить саме CD-ланцюжок |
| `image.repository` порожній у чарті | Його передає Argo CD (див. вище) |
| Файл модуля Argo CD названо `argo_cd.tf` | У структурі завдання там помилково `jenkins.tf` |
| Папка `lesson-8-9/` | У завданні — `Progect/`; лишаємо назву за уроком, як у попередніх ДЗ |

## Обмеження навчального AWS-акаунта

Проєкт розгортається в спільному навчальному акаунті, де мій IAM-користувач **не має `iam:CreateRole`** і не має access keys. Як і в ДЗ7, кластер працює з готовими ролями `focc-eks-cluster-role` і `focc-eks-managed-node-role`: Terraform їх лише читає, не змінює й не видаляє. Історія рішення — у [README lesson-7](../lesson-7/README.md#чому-готові-ролі-і-чому-не-auto-mode). Для CI/CD це дає ще три наслідки:

1. **Push в ECR із Kaniko.** Зазвичай поду Jenkins дають IAM-роль з правом push (IRSA або Pod Identity), але для цього треба створити роль. Роль вузлів уміє лише pull. Тому Terraform бере тимчасовий токен ECR (`data "aws_ecr_authorization_token"`, діє **12 годин**) і кладе його в Secret `ecr-docker-config`, який монтується в Kaniko як `/kaniko/.docker/config.json`. Якщо токен протух (Kaniko падає з помилкою авторизації в ECR), досить знову виконати `terraform apply`: він візьме новий токен і оновить Secret.
2. **EBS CSI driver вимкнений, Jenkins без постійного диска.** Контролеру драйвера потрібна IAM-роль з `AmazonEBSCSIDriverPolicy` (через IRSA). Перша спроба — аддон без ролі: поди `ebs-csi-node` запустилися, а `ebs-csi-controller` пішов у `CrashLoopBackOff`, аддон завис у `CREATING`. Лог контролера:
   ```
   Failed health check (verify network connection and IAM credentials): dry-run EC2 API call failed:
   operation error EC2: DescribeAvailabilityZones, get identity: get credentials: ... no EC2 IMDS role found
   ```
   Тобто власної ролі в нього немає, а роль вузла (через IMDS) йому недоступна — і в ній усе одно немає прав на диски. Готових ролей для EBS CSI в акаунті немає:
   ```bash
   aws iam list-roles --query "Roles[?contains(RoleName, 'ebs') || contains(RoleName, 'EBS') || contains(RoleName, 'csi') || contains(RoleName, 'CSI')].[RoleName, Arn]" --output table   # порожньо
   ```
   Тому аддон видалено (`aws eks delete-addon`), а в коді він вмикається лише разом із роллю: `enable_ebs_csi_driver = var.ebs_csi_role_arn != null`. В акаунті з правом створювати ролі досить передати ARN ролі в `ebs_csi_role_arn`.
   Наслідок для Jenkins: `persistence.enabled: false`. Налаштування не губляться (їх щоразу відновлює JCasC), губиться лише історія білдів після перезапуску пода Jenkins.
3. **Токен GitHub** — fine-grained PAT з доступом лише до `goit-devops-argo` (Contents: Read and write) і терміном 7 днів. Передається через змінну середовища `TF_VAR_github_token`, у Git не потрапляє. У стейті Terraform він є (як і будь-які secret-дані Kubernetes), тому стейт у S3 зашифрований.

## Результат перевірки (12.12.2026)

| Етап | Що відбулося |
|---|---|
| `terraform apply` | VPC + EKS (21 ресурс; 22-й, аддон EBS CSI, не запустився — див. обмеження), потім ще 13 (S3, ECR, Jenkins, Argo CD) |
| Білд #1 | Запустив `pollSCM` одразу після створення джоби, 1 хв 52 с: образ `v1` в ECR, коміт `ci: django image v1` у `goit-devops-argo` |
| Argo CD | Сам синхронізував: `v0` (`ImagePullBackOff`) → `v1`, **Synced + Healthy**, сайт працює з PostgreSQL 16 |
| Повний цикл | Зміна тексту сторінки → push у `lesson-8-9` → білд #2 сам («Started by an SCM change»), 44 с → коміт `ci: django image v2` → Argo CD розгорнув `v2` (Deployment rev 3). Від push до нової версії на сайті ~5 хв без жодних ручних дій |
| Видалення | `kubectl delete application` → `destroy` модулів Jenkins і Argo CD (6) → `destroy` решти (28). Перевірено через AWS CLI: нічого не лишилось |

## Команди

Усе виконується в **AWS CloudShell** (us-east-1; там є AWS CLI, Terraform, Helm, kubectl).

### 0. Підготовка (один раз)

**GitOps-репозиторій** уже створено: **https://github.com/Vi-encore/goit-devops-argo** (публічний, гілка `main`, у ньому `charts/django-app` з тегом `v0`). Для іншого акаунта його можна створити так само: публічний репозиторій з копією `lesson-8-9/charts/django-app` у `charts/django-app`, а URL передати в змінну `gitops_repo_url`.

**Токен GitHub.** Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token: Only select repositories → `goit-devops-argo`, Repository permissions → **Contents: Read and write**, Expiration 7 днів.

**CloudShell:**

```bash
export TF_DATA_DIR=/tmp/tf-lesson8-9   # провайдери не вміщаються в домашню папку (1 ГБ)

git clone -b lesson-8-9 https://github.com/Vi-encore/goit-devops-hw.git   # або git pull в наявній копії
cd goit-devops-hw/lesson-8-9

# Токен GitHub — у змінну середовища, без виводу на екран і в історію
read -rs TF_VAR_github_token && export TF_VAR_github_token
```

### 1. Інфраструктура: Terraform

Бакет для стейту створює цей самий проєкт, тому перший запуск — з локальним стейтом. Спершу кластер, потім Jenkins і Argo CD: провайдерам `helm` і `kubernetes` потрібна адреса кластера, якої до його створення ще немає.

```bash
sed -i 's/^/# /' backend.tf          # тимчасово вимкнути S3-бекенд
terraform init

terraform apply -target=module.vpc -target=module.eks   # VPC + EKS + вузли, ~15–25 хв
terraform apply                      # S3, ECR, Jenkins, Argo CD, ~5–10 хв

git checkout backend.tf              # повернути бекенд
terraform init -migrate-state        # стейт у S3 (yes)
terraform plan                       # може показати оновлення Secret з токеном ECR (токен щоразу новий) — це очікувано

terraform output
```

| Команда | Що робить |
|---|---|
| `terraform init` | Завантажує провайдери (aws, helm, kubernetes), підключає модулі й бекенд |
| `terraform apply -target=module.vpc -target=module.eks` | Створює мережу і кластер. `module.vpc` потрібен явно: з одним `-target=module.eks` Terraform бере лише VPC і приватні підмережі, на які посилається EKS, — без NAT і маршрутів вузли не підключаться до кластера |
| `terraform apply` | Створює решту: ECR, S3, Jenkins, Argo CD |
| `terraform output` | Адреси Jenkins і Argo CD, команди для паролів, URL ECR |
| `terraform destroy` | Видаляє все (див. розділ «Видалення») |

```bash
aws eks update-kubeconfig --region us-west-2 --name lesson-8-9-eks-vm2026
kubectl get nodes                    # 3 вузли Ready
kubectl get pods -n jenkins
kubectl get pods -n argocd
```

### 2. Перевірка Jenkins job

```bash
terraform output -raw jenkins_url; echo
eval "$(terraform output -raw jenkins_admin_password_command)"   # пароль admin
```

1. Відкрити `jenkins_url`, увійти як `admin`.
2. Джоба **`django-ci`** уже є (її створив JCasC), а білд **#1** уже пройшов або йде: `pollSCM` бачить, що білдів ще не було, і запускає перший сам («Started by an SCM change»). Далі він сам запускає білд після кожного нового коміту в `lesson-8-9`. Вручну — **Build with Parameters** → **Build**.
3. Поки йде білд, видно под-агент:
   ```bash
   kubectl get pods -n jenkins       # django-ci-1-xxxxx з 3 контейнерами
   ```
4. **Console Output** білда: Kaniko `Pushed …/lesson-8-9-ecr-vm2026@sha256:…`, потім `[main …] ci: django image v1`, `main -> main` і `Finished: SUCCESS`. Токен GitHub у логу замаскований (`****`).
5. Результат:
   ```bash
   aws ecr describe-images --repository-name lesson-8-9-ecr-vm2026 --region us-west-2 \
     --query 'imageDetails[].imageTags'                             # є тег v1
   ```
   У GitHub `goit-devops-argo` → коміт `ci: django image v1` від `Jenkins CI`, у `values.yaml` — `tag: "v1"`.

### 3. Результат в Argo CD

```bash
terraform output -raw argocd_url; echo
eval "$(terraform output -raw argocd_admin_password_command)"     # пароль admin
```

1. Відкрити `argocd_url`, увійти як `admin`.
2. Application **`django-app`**: до першого білда — `Synced`, але `Progressing` (тег `v0`, образу немає, поди в `ImagePullBackOff`). Білд №1 стартує сам одразу після apply, тож цей стан видно лише перші хвилини. Через ~3 хв після білда (або кнопка **Refresh**) — новий коміт, **Synced** + **Healthy**. В Application видно дерево ресурсів: Deployment, ReplicaSet, поди, Service, HPA, ConfigMap, Secret, PostgreSQL.
3. Те саме з консолі:
   ```bash
   kubectl get applications -n argocd                               # SYNC STATUS Synced, HEALTH Healthy
   kubectl get pods,svc,hpa -n django
   kubectl get deploy django-app-django -n django -o jsonpath='{.spec.template.spec.containers[0].image}'; echo   # …:v1
   kubectl get svc django-app-django -n django                      # EXTERNAL-IP — адреса сайту
   ```
4. `http://<EXTERNAL-IP>` (через 2–5 хв, поки LoadBalancer стане активним) — сторінка Django з підключенням до PostgreSQL.

### 4. Повний цикл: зміна → нова версія без ручного втручання

1. Змінити щось у `django/` (наприклад, текст сторінки) і запушити в `lesson-8-9`.
2. За ≤5 хв `pollSCM` запускає білд №2 → в ECR з'являється `v2` → у GitOps-репозиторії коміт `ci: django image v2`.
3. За ~3 хв Argo CD синхронізує: поди перезапускаються з образом `v2`, на сайті нова версія.

`selfHeal` можна перевірити так: `kubectl delete svc django-app-django -n django`. Argo CD сам створить Service знову (з новим LoadBalancer).

### 5. Видалення

Спершу все, що створює LoadBalancer'и (застосунок, Jenkins, Argo CD), інакше вони не дадуть видалити VPC:

```bash
# Застосунок: finalizer видаляє його ресурси разом з LoadBalancer
kubectl delete application django-app -n argocd
kubectl get svc -n django            # No resources found

# Jenkins і Argo CD
terraform destroy -target=module.argo_cd -target=module.jenkins   # 6 to destroy
kubectl get svc -A | grep LoadBalancer   # порожньо

# Решта: стейт назад у локальний файл, потім destroy
sed -i 's/^/# /' backend.tf
terraform init -migrate-state        # yes
terraform destroy                    # 28 to destroy, ~15 хв
git checkout backend.tf
rm -f terraform.tfstate*
```

Якщо CloudShell перезапускався і `destroy` питає `var.github_token`, можна ввести будь-що: при видаленні токен не використовується.

Перевірка, що нічого не лишилось:

```bash
aws eks list-clusters --region us-west-2
aws ec2 describe-vpcs --region us-west-2 --filters Name=tag:Owner,Values=vm2026 --query "Vpcs[].VpcId"
aws ec2 describe-nat-gateways --region us-west-2 --filter Name=tag:Owner,Values=vm2026 --query "NatGateways[].[NatGatewayId,State]"   # лише deleted
aws ecr describe-repositories --region us-west-2 --query "repositories[].repositoryName" | grep vm2026
aws s3 ls | grep vm2026
```

Наостанок: видалити токен GitHub (Settings → Fine-grained tokens → Delete). Репозиторій `goit-devops-argo` безкоштовний, його можна лишити.

> ⚠️ EKS (~$0.10/год), 3 вузли t3.medium (~$0.04/год кожен), NAT Gateway і три LoadBalancer'и платні: разом приблизно $0.5/год. Видаляйте все одразу після перевірки.
