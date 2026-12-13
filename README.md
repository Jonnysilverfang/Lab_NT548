# NT548 - Công nghệ DevOps và Ứng dụng

Repository lưu trữ mã nguồn các bài tập thực hành môn **Công nghệ DevOps và Ứng dụng (NT548)** — Khoa Mạng máy tính và Truyền thông, Trường Đại học Công nghệ Thông tin (UIT).

## Mục lục
- [Bài Tập Thực Hành 01: Quản lý hạ tầng AWS bằng Terraform & CloudFormation](#bài-tập-thực-hành-01-quản-lý-và-triển-khai-hạ-tầng-aws-bằng-terraform--cloudformation)
- [Bài Tập Thực Hành 02: Tự động hóa CI/CD Hạ tầng AWS & Microservices](#bài-tập-thực-hành-02-quản-lý-và-triển-khai-hạ-tầng-aws--microservices-với-github-actions-aws-codepipeline-và-jenkins)
  - [Câu 1: Terraform + Checkov + GitHub Actions](#câu-1-triển-khai-hạ-tầng-aws-với-terraform-checkov-và-github-actions)
  - [Câu 2: CloudFormation + cfn-lint + Taskcat + AWS CodePipeline](#câu-2-triển-khai-hạ-tầng-aws-với-cloudformation-cfn-lint-taskcat-và-aws-codepipeline)
  - [Câu 3: Microservices CI/CD với Jenkins, SonarQube, Trivy, Docker & Kubernetes](#câu-3-quản-lý-ci-cd-cho-ứng-dụng-microservices-với-jenkins-sonarqube-trivy-docker--kubernetes)
- [Bài Tập Thực Hành 03: Hệ thống giám sát Microservices trên Kubernetes với Prometheus, Grafana & Alertmanager](#bài-tập-thực-hành-03-xây-dựng-hệ-thống-giám-sát-cho-ứng-dụng-microservices-trên-kubernetes-với-prometheus-grafana-và-alertmanager)
  - [1. Triển khai kube-prometheus-stack bằng Helm trên cụm Cilium CNI](#1-cài-đặt-cụm-kubernetes-với-cilium-cni--triển-khai-kube-prometheus-stack-bằng-helm)
  - [2. Cấu hình cert-manager & Cilium TLS Ingress (HTTPS)](#2-cài-đặt-cert-manager-và-cấu-hình-https-tls-qua-cilium-ingress)
  - [3. Triển khai 3 Microservices có HTTP Metrics & ServiceMonitor](#3-triển-khai-ứng-dụng-3-microservices--thu-thập-metrics-với-servicemonitor)
  - [4. Cảnh báo PrometheusRule & Alertmanager qua Slack + Email](#4-tạo-prometheusrule--cấu-hình-alertmanager-gửi-cảnh-báo-qua-slack-và-email)
  - [5. Tự xây dựng 2 Grafana Dashboards dạng JSON nạp qua ConfigMap](#5-tự-xây-dựng-2-grafana-dashboards-dạng-json--nạp-qua-configmap)

---

## Bài Tập Thực Hành 01: Quản lý và triển khai hạ tầng AWS bằng Terraform & CloudFormation

### 1. Kiến trúc hạ tầng triển khai

Hạ tầng AWS (Region mặc định: `ap-southeast-1` - Singapore) được thiết kế theo mô hình **Module hóa** gồm 3 module độc lập (`vpc`, `security_groups`, `ec2`):

- **Module VPC (`10.0.0.0/16` cho Terraform / `10.1.0.0/16` cho CloudFormation):**
  - `Public Subnet` (kết nối Internet trực tiếp qua **Internet Gateway**).
  - `Private Subnet` (kết nối ra ngoài Internet một chiều qua **NAT Gateway** + **Elastic IP** đặt tại Public Subnet).
  - `Default Security Group` được quản lý chặt chẽ (chỉ cho phép giao tiếp nội bộ).
  - `Public Route Table` (`0.0.0.0/0` -> Internet Gateway) và `Private Route Table` (`0.0.0.0/0` -> NAT Gateway).
- **Module Security Groups:**
  - `Public EC2 Security Group`: Chỉ cho phép kết nối SSH (`port 22`) từ địa chỉ IP cụ thể của người dùng (`AllowedSshCidr`).
  - `Private EC2 Security Group`: Chỉ cho phép kết nối SSH (`port 22`) và `ICMP` có nguồn xuất phát từ **Public EC2 Security Group**.
- **Module EC2:**
  - `Public EC2 Instance` (Amazon Linux 2023, `t3.micro`): Có Public IP, đóng vai trò Bastion Host.
  - `Private EC2 Instance` (Amazon Linux 2023, `t3.micro`): Không có Public IP, chỉ có thể truy cập nội bộ từ Public EC2 qua SSH.

### 2. Cấu trúc thư mục Lab 1

```text
lab1/
├── terraform/                      # Triển khai bằng Terraform Modules
│   ├── providers.tf                # Cấu hình AWS, TLS, Local providers
│   ├── variables.tf                # Khai báo biến đầu vào (Region, CIDR, SSH IP...)
│   ├── main.tf                     # Root module kết nối 3 modules con
│   ├── outputs.tf                  # Xuất VPC ID, IP và lệnh SSH kiểm thử
│   └── modules/
│       ├── vpc/                    # VPC, Default SG, Subnets, IGW, NAT GW, Route Tables
│       ├── security_groups/        # Public SG & Private SG
│       └── ec2/                    # Tự động sinh SSH Key Pair (.pem) & tạo 2 EC2 Instances
│
└── cloudformation/                 # Triển khai bằng AWS CloudFormation (Nested Stacks)
    ├── root.yaml                   # Master Stack điều phối 3 Nested Stacks
    ├── lab1.yaml                   # Bản template đơn (Single-stack) dùng để tham khảo/upload nhanh
    ├── deploy.sh                   # Script tự động đóng gói S3, tạo Key Pair & deploy
    ├── destroy.sh                  # Script tự động xóa Stack, Key Pair & dọn S3 bucket
    └── modules/
        ├── vpc.yaml                # Module mạng
        ├── security-groups.yaml    # Module bảo mật
        └── ec2.yaml                # Module máy chủ EC2
```

### 3. Hướng dẫn chạy Lab 1

#### A. Triển khai bằng Terraform (`lab1/terraform`)
```bash
cd lab1/terraform
terraform init
terraform validate

MY_IP="$(curl -s https://checkip.amazonaws.com)/32"
terraform plan -var="allowed_ssh_cidr=${MY_IP}"
terraform apply -var="allowed_ssh_cidr=${MY_IP}"

# Xóa toàn bộ hạ tầng sau khi kiểm thử:
terraform destroy -var="allowed_ssh_cidr=${MY_IP}"
```

#### B. Triển khai bằng CloudFormation (`lab1/cloudformation`)
```bash
cd lab1/cloudformation
chmod +x deploy.sh destroy.sh
./deploy.sh

# Xóa toàn bộ Stack, Key Pair & S3 Bucket sau khi kiểm thử:
./destroy.sh
```

### 4. Các Test Cases kiểm chứng hạ tầng (Lab 1)

| Mã TC | Hạng mục kiểm tra | Cách thực hiện | Kết quả mong đợi |
| :--- | :--- | :--- | :--- |
| **TC01** | VPC, Subnets, Route Tables & Modules | Kiểm tra `Outputs` trên CLI và mục **VPC -> Resource Map** trên AWS Console. | Public Subnet định tuyến qua `IGW`; Private Subnet định tuyến qua `NAT Gateway`. |
| **TC02** | Bảo mật SSH vào Public EC2 | Chạy lệnh SSH vào Public EC2 từ máy người dùng:<br>`ssh -i <key>.pem ec2-user@<PUBLIC_EC2_IP>` | Kết nối SSH thành công từ đúng IP của người dùng (các IP khác bị chặn bởi `Public SG`). |
| **TC03** | Cô lập Private EC2 khỏi Internet | Từ máy cá nhân bên ngoài Internet, thử kết nối thẳng tới Private IP:<br>`ssh -o ConnectTimeout=5 ec2-user@<PRIVATE_EC2_IP>` | Kết nối bị từ chối / `Connection timed out` do Private EC2 không có Public IP. |
| **TC04** | Truy cập Private EC2 xuyên qua Public EC2 | Dùng SSH ProxyJump (`-J`) từ máy cá nhân nhảy qua Public EC2:<br>`ssh -i <key>.pem -J ec2-user@<PUBLIC_EC2_IP> ec2-user@<PRIVATE_EC2_IP>` | Đăng nhập SSH thành công vào bên trong máy `Private EC2`. |
| **TC05** | Kiểm tra kết nối Internet qua NAT Gateway | Đứng bên trong terminal của **Private EC2**, chạy:<br>`ping -c 4 8.8.8.8` và `curl -s https://checkip.amazonaws.com` | Ping thành công (`0% packet loss`) và IP trả về trùng khớp với **Public IP của NAT Gateway**. |

---

## Bài Tập Thực Hành 02: Quản lý và triển khai hạ tầng AWS & Microservices với GitHub Actions, AWS CodePipeline và Jenkins

### 1. Cấu trúc thư mục Lab 2

```text
.github/
└── workflows/
    └── lab2-terraform.yml          # Câu 1: GitHub Actions workflow (Checkov + Terraform CI/CD)

lab2/
├── cau1-terraform-gha/             # Câu 1: Terraform Modules nâng cấp chuẩn bảo mật Checkov + S3 Backend
│   ├── providers.tf                # Cấu hình S3 Remote State Backend
│   ├── variables.tf
│   ├── main.tf
│   ├── outputs.tf
│   └── modules/                    # vpc, security_groups, ec2 (IMDSv2, EBS Encryption, IAM Role)
│
├── cau2-cfn-codepipeline/          # Câu 2: CloudFormation CI/CD với AWS CodeBuild & CodePipeline
│   ├── template.yaml               # CloudFormation hạ tầng VPC, NAT GW, Route Tables, SG, EC2
│   ├── .taskcat.yml                # Cấu hình kiểm thử tự động End-to-End bằng Taskcat
│   ├── buildspec.yml               # Kịch bản AWS CodeBuild chạy cfn-lint và Taskcat
│   ├── cicd-pipeline.yaml          # (Tùy chọn) IaC khởi tạo nhanh CodeCommit + CodeBuild + CodePipeline
│   ├── setup-pipeline.sh
│   └── destroy-pipeline.sh
│
└── cau3-microservices-cicd/        # Câu 3: Microservices CI/CD với Jenkins, SonarQube, Trivy & K8s
    ├── Jenkinsfile                 # Pipeline 5 Stages: Pytest -> SonarQube -> Docker -> Trivy -> K8s
    ├── sonar-project.properties    # Cấu hình quét chất lượng mã nguồn SonarQube
    ├── cicd/
    │   ├── Dockerfile.jenkins      # Custom Jenkins LTS tích hợp pytest, docker-cli, kubectl, sonar-scanner, trivy
    │   └── docker-compose.yml      # Khởi chạy Jenkins (:8080) & SonarQube Community (:9001)
    ├── services/
    │   ├── user-service/           # Microservice quản lý người dùng (Flask + Pytest + Dockerfile)
    │   └── order-service/          # Microservice đơn hàng gọi sang user-service qua K8s DNS
    └── k8s/
        ├── user-service.yaml       # Deployment (2 replicas) + ClusterIP Service (:5000)
        └── order-service.yaml      # Deployment (2 replicas) + NodePort Service (:5001 -> :30081)
```

### 2. Cài đặt môi trường chuẩn bị (Lab 2)

```bash
# Kiểm tra các công cụ cần thiết trên máy Linux:
aws --version             # AWS CLI v2 (đã chạy aws configure)
terraform -version        # Terraform >= 1.5.0
docker --version          # Docker Engine & Docker Compose v2+
minikube version          # Minikube (tạo cụm Kubernetes local cho Câu 3)
kubectl version --client  # Kubernetes CLI
```

---

### Câu 1: Triển khai hạ tầng AWS với Terraform, Checkov và GitHub Actions

#### 1. Thiết lập môi trường & GitHub Secrets
1. Tạo S3 Bucket để lưu trữ tập trung `terraform.tfstate` cho GitHub Actions:
   ```bash
   aws s3 mb s3://nt548-lab2-tfstate-<AWS_ACCOUNT_ID> --region ap-southeast-1
   ```
   *(Cập nhật tên bucket tương ứng vào khối `backend "s3"` trong `lab2/cau1-terraform-gha/providers.tf`).*
2. Trên GitHub Repository, vào **Settings -> Secrets and variables -> Actions**, thêm 2 Repository Secrets:
   - `AWS_ACCESS_KEY_ID`
   - `AWS_SECRET_ACCESS_KEY`

#### 2. Cách chạy Pipeline trên GitHub Actions
- **Tự động kiểm tra bảo mật & lập kế hoạch (`push`):** Khi đẩy thay đổi trong `lab2/cau1-terraform-gha/**` lên nhánh `main`, GitHub Actions tự động kích hoạt:
  1. Quét tuân thủ và bảo mật mã Terraform bằng **Checkov** (`bridgecrewio/checkov-action`, chế độ `soft_fail: false` chặn ngay nếu vi phạm).
  2. Chạy `terraform fmt -check`, `terraform init` (kết nối S3 Backend), `terraform validate` và `terraform plan`.
- **Triển khai (`apply`) hoặc Thu hồi (`destroy`) hạ tầng:**
  1. Mở tab **Actions** trên GitHub -> chọn workflow **`Lab 2 - Câu 1: Terraform CI/CD with Checkov`**.
  2. Nhấn **Run workflow** -> chọn `apply` để triển khai toàn bộ hạ tầng lên AWS (hoặc chọn `destroy` để xóa sạch hạ tầng sau khi kiểm thử).

#### 3. Kiểm tra kết quả Câu 1
- Kiểm tra log bước **Checkov** báo xanh (`Failed checks: 0`) và bước **Terraform Apply** xuất bảng `Outputs` (`vpc_id`, `nat_gateway_ip`, `public_ec2_ip`, `private_ec2_ip`).
- Hoặc kiểm tra trực tiếp từ máy local qua S3 Remote State:
  ```bash
  cd lab2/cau1-terraform-gha
  terraform init && terraform output
  ```

---

### Câu 2: Triển khai hạ tầng AWS với CloudFormation, `cfn-lint`, `Taskcat` và AWS CodePipeline

#### 1. Luồng hoạt động CI/CD trên AWS
1. **Source Stage (`AWS CodeCommit`):** Lưu trữ 3 file `template.yaml`, `.taskcat.yml`, `buildspec.yml` trong kho `nt548-lab2-cfn-repo` (nhánh `main`).
2. **Build & Test Stage (`AWS CodeBuild`):** Đọc `buildspec.yml` thực hiện:
   - Cài đặt `"setuptools<81"`, `cfn-lint`, `taskcat`.
   - Kiểm tra tĩnh cú pháp CloudFormation bằng `cfn-lint template.yaml`.
   - Kiểm thử động End-to-End bằng `taskcat test run` (tự động dựng Stack thử nghiệm trên `ap-southeast-1`, xác nhận `CREATE_COMPLETE` và tự động dọn dẹp Stack thử nghiệm).
3. **Deploy Stage (`AWS CloudFormation`):** Tự động nhận `BuildArtifact::template.yaml` để triển khai (`CREATE_UPDATE`) Stack hạ tầng chính thức.

#### 2. Cách thiết lập và chạy Câu 2
- **Cách 1 — Cấu hình trực tiếp trên AWS Web Console:**
  1. Tạo kho **AWS CodeCommit** (`nt548-lab2-cfn-repo`) và đẩy 3 file `template.yaml`, `.taskcat.yml`, `buildspec.yml` lên nhánh `main`:
     ```bash
     cd lab2/cau2-cfn-codepipeline
     git init -b main
     git config credential.helper '!aws codecommit credential-helper $@'
     git config credential.UseHttpPath true
     git add template.yaml .taskcat.yml buildspec.yml
     git commit -m "init cfn pipeline"
     git push https://git-codecommit.ap-southeast-1.amazonaws.com/v1/repos/nt548-lab2-cfn-repo main
     ```
  2. Tạo project **AWS CodeBuild** sử dụng `buildspec.yml` (cấp quyền cho Service Role của CodeBuild để `Taskcat` tạo/xóa Stack kiểm thử).
  3. Tạo **AWS CodePipeline** nối 3 giai đoạn: **CodeCommit** -> **CodeBuild** -> **CloudFormation** (`Action mode: Create or update a stack`, `Artifact: BuildArtifact`, `File name: template.yaml`).
- **Cách 2 — Chạy tự động bằng Script CLI:**
  ```bash
  cd lab2/cau2-cfn-codepipeline
  chmod +x setup-pipeline.sh destroy-pipeline.sh
  ./setup-pipeline.sh
  ```

#### 3. Kiểm tra kết quả & Dọn dẹp Câu 2
- Quan sát cả 3 Stages (`Source`, `Build`, `Deploy`) chuyển sang trạng thái **`Succeeded`** trên giao diện AWS CodePipeline, đồng thời kiểm tra Outputs của Stack vừa tạo trên CloudFormation.
- Sau khi hoàn tất kiểm thử, xóa Stack hạ tầng trên CloudFormation (hoặc chạy `./destroy-pipeline.sh`) để tránh phát sinh chi phí NAT Gateway.

---

### Câu 3: Quản lý CI/CD cho ứng dụng Microservices với Jenkins, SonarQube, Trivy, Docker & Kubernetes

#### 1. Khởi tạo cụm Kubernetes (Minikube) và hạ tầng Jenkins + SonarQube
```bash
cd lab2/cau3-microservices-cicd/cicd

# 1. Khởi động cụm Kubernetes local với profile "lab2"
minikube start -p lab2 --driver=docker

# 2. Xuất file kubeconfig độc lập cho container Jenkins
kubectl config view --context=lab2 --flatten --minify > kubeconfig.yaml
chmod 644 kubeconfig.yaml

# 3. Build và khởi chạy Jenkins (port 8080) + SonarQube LTS (port 9001)
docker compose up -d --build
```

#### 2. Cấu hình SonarQube & Jenkins Pipeline
1. **Trên SonarQube (`http://localhost:9001`):**
   - Đăng nhập bằng tài khoản mặc định `admin` / `admin` và đổi mật khẩu.
   - Vào **My Account -> Security -> Generate Tokens**, tạo **Global Analysis Token** và lưu lại mã token.
2. **Trên Jenkins (`http://localhost:8080`):**
   - Lấy mật khẩu mở khóa lần đầu:
     ```bash
     docker exec nt548-jenkins cat /var/jenkins_home/secrets/initialAdminPassword
     ```
   - Chọn **Install suggested plugins**.
   - Vào **Manage Jenkins -> Credentials -> (global) -> Add Credentials**: chọn loại **`Secret text`**, dán mã token SonarQube vào ô **Secret**, đặt **ID** là **`sonarqube-token`**.
   - Tạo **New Item** tên `nt548-microservices-pipeline` (loại **Pipeline**):
     - **Definition**: `Pipeline script from SCM` -> **SCM**: `Git`
     - **Repository URL**: `https://github.com/Jonnysilverfang/Lab_NT548.git`
     - **Branch**: `*/main`
     - **Script Path**: `lab2/cau3-microservices-cicd/Jenkinsfile`
   - Nhấn **Save** và bấm **`Build Now`**.

#### 3. Kiểm tra kết quả triển khai Câu 3
1. **Trên Jenkins (`http://localhost:8080`):** Cả 5 Stages đều báo xanh lá (`1. Unit Tests` -> `2. SonarQube Code Quality` -> `3. Build Docker Images` -> `4. Trivy Security Scan` -> `5. Deploy to Kubernetes`).
2. **Trên SonarQube (`http://localhost:9001/dashboard?id=nt548-microservices`):** Dự án `NT548 Lab2 Microservices` đạt trạng thái **`Quality Gate: Passed`**.
3. **Trên cụm Kubernetes & kiểm thử gọi API thực tế giữa 2 Microservices:**
   ```bash
   # Kiểm tra 4 Pods (2 replicas user-service + 2 replicas order-service) và Services
   minikube -p lab2 kubectl -- get pods,svc -o wide

   # Gọi API tới order-service qua NodePort 30081 (order-service tự động gọi nội bộ sang user-service)
   MINIKUBE_IP=$(minikube ip -p lab2)
   curl -s "http://${MINIKUBE_IP}:30081/health"
   curl -s "http://${MINIKUBE_IP}:30081/orders" | python3 -m json.tool
   ```
   Kết quả JSON trả về danh sách đơn hàng đã được ghép thông tin `"customer_name"` từ `user-service`:
   ```json
   [
     {
       "customer_name": "Nguyen Minh Nhat",
       "item": "AWS Cloud Credits",
       "order_id": 101,
       "price": 50,
       "user_id": 1
     },
     {
       "customer_name": "Tran Thi Binh",
       "item": "Kubernetes Cluster Plan",
       "order_id": 102,
       "price": 120,
       "user_id": 2
     }
   ]
   ```

#### 4. Dừng môi trường sau khi hoàn tất kiểm thử
```bash
cd lab2/cau3-microservices-cicd/cicd
docker compose down
minikube stop -p lab2
```

---

## Bài Tập Thực Hành 03: Xây dựng hệ thống giám sát cho ứng dụng Microservices trên Kubernetes với Prometheus, Grafana và Alertmanager

### Tổng quan kiến trúc & Phiên bản Helm Charts sử dụng

| Thành phần | Helm Chart / Công cụ | Phiên bản cố định | Vai trò trong hệ thống |
| :--- | :--- | :---: | :--- |
| **Kubernetes Cluster** | Minikube (`--driver=docker`) | `v1.37.0` | Cụm Kubernetes chạy ứng dụng và hệ thống giám sát |
| **CNI & Ingress** | `cilium/cilium` | **`1.20.5`** | Mạng CNI thuần eBPF, L2 LoadBalancer & Cilium Ingress Controller (`ingressClassName: cilium`) |
| **TLS Certificates** | `jetstack/cert-manager` | **`v1.21.3`** | Cấp phát tự động chứng chỉ TLS qua `ClusterIssuer` Self-Signed |
| **Monitoring Stack** | `prometheus-community/kube-prometheus-stack` | **`96.2.1`** | Prometheus Operator, Prometheus, Alertmanager, Grafana, Node Exporter, `kube-state-metrics` (Namespace: `monitoring`) |
| **Ứng dụng Microservices** | `user-service`, `product-service`, `order-service` | `1.0` | 3 Microservices (Namespace: `app`), cả 3 đều expose `/metrics` HTTP (`http_requests_total`, `http_status`, `http_request_duration_seconds`) |

### Cấu trúc thư mục `lab3/`

```text
lab3/
├── cilium/
│   ├── cni-bootstrap.yaml              # Bootstrap CNI manifest cho Minikube containerd
│   ├── values.yaml                     # Cấu hình Cilium v1.20.5 (eBPF masquerade, tproxy, L2 LB, Cilium Ingress)
│   └── lb-ippool.yaml                  # CiliumLoadBalancerIPPool (192.168.67.200) & CiliumL2AnnouncementPolicy
│
├── monitoring/
│   ├── values.yaml                     # Cấu hình kube-prometheus-stack v96.2.1 (KHÔNG chứa mật khẩu/token)
│   ├── servicemonitor.yaml             # CRD ServiceMonitor thu thập /metrics từ 3 Microservices
│   └── prometheusrule.yaml             # CRD PrometheusRule định nghĩa 3 luật cảnh báo tùy chỉnh
│
├── ingress/
│   ├── cluster-issuer.yaml             # ClusterIssuer self-signed (cert-manager)
│   └── monitoring-ingress.yaml         # 3 Ingress HTTPS (ingressClassName: cilium) cho Grafana, Prometheus, Alertmanager
│
├── app/
│   ├── k8s/
│   │   └── microservices.yaml          # Namespace 'app' + 3 Deployments (2 replicas) + 3 Services (named port: http-metrics)
│   └── services/
│       ├── user-service/               # Quản lý người dùng (:5000) + /metrics
│       ├── product-service/            # Quản lý sản phẩm (:5002) + /metrics
│       └── order-service/              # Quản lý đơn hàng (:5001) gọi user & product + /simulate-error + /metrics
│
└── dashboards/
    ├── k8s-namespace-dashboard.json    # Dashboard 1: CPU, RAM, số lượng & trạng thái Pod (có biến lọc $namespace)
    ├── microservices-app-dashboard.json# Dashboard 2: Request Rate, Error Rate, Latency (p95/avg), Replicas
    └── dashboards-configmap.yaml       # ConfigMap (label grafana_dashboard: "1") tự động nạp cả 2 JSON vào Grafana
```

### Cài đặt môi trường chuẩn bị (Lab 3)

```bash
# Kiểm tra các công cụ CLI cần thiết:
docker --version
minikube version
kubectl version --client
helm version --short

# Thêm 3 kho Helm chính thức:
helm repo add cilium https://helm.cilium.io/
helm repo add jetstack https://charts.jetstack.io
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
```

---

### 1. Cài đặt cụm Kubernetes với Cilium CNI & Triển khai `kube-prometheus-stack` bằng Helm

```bash
cd lab3

# 1.1. Khởi tạo cụm Kubernetes profile "lab3" và cài đặt Cilium CNI (v1.20.5)
minikube start -p lab3 --driver=docker --cni=cilium/cni-bootstrap.yaml --cpus=4 --memory=6144

NODE_IP=$(minikube ip -p lab3)
helm upgrade --install cilium cilium/cilium \
  --version 1.20.5 \
  --namespace kube-system \
  -f cilium/values.yaml \
  --set k8sServiceHost="${NODE_IP}"

# Gỡ kube-proxy mặc định và cấu hình ưu tiên PREROUTING cho Cilium eBPF Ingress, đồng thời trỏ CoreDNS ra DNS công cộng
kubectl -n kube-system delete ds kube-proxy --ignore-not-found=true
kubectl -n kube-system delete cm kube-proxy --ignore-not-found=true
docker exec lab3 sh -c "iptables-save | grep -v KUBE | iptables-restore; iptables -t mangle -I PREROUTING 1 -i lxc+ -j ACCEPT; iptables -t raw -I PREROUTING 1 -i lxc+ -j ACCEPT"
kubectl get cm coredns -n kube-system -o yaml | sed "s|forward \. /etc/resolv.conf|forward . 8.8.8.8 1.1.1.1|g" | kubectl apply -f -
kubectl rollout restart deployment/coredns -n kube-system
kubectl wait --for=condition=Ready nodes --all --timeout=180s

# 1.2. Tạo namespace monitoring và Kubernetes Secret lưu tài khoản admin cho Grafana (không lưu trong values.yaml)
kubectl create namespace monitoring
kubectl create secret generic grafana-admin-secret \
  --namespace monitoring \
  --from-literal=admin-user=admin \
  --from-literal=admin-password='CHANGE_ME_STRONG_PASSWORD'

# Tạo Secret rỗng/thật cho Alertmanager trước khi cài đặt stack
kubectl create secret generic alertmanager-credentials \
  --namespace monitoring \
  --from-literal=slack-webhook-url='https://hooks.slack.com/services/YOUR/SLACK/WEBHOOK' \
  --from-literal=smtp-password='YOUR_16_CHAR_GMAIL_APP_PASSWORD'

# 1.3. Triển khai kube-prometheus-stack (version cố định: 96.2.1)
helm upgrade --install kube-prom prometheus-community/kube-prometheus-stack \
  --version 96.2.1 \
  --namespace monitoring \
  -f monitoring/values.yaml

# Kiểm tra kết quả Câu 1:
helm list -n monitoring
kubectl get pods,svc -n monitoring
```

---

### 2. Cài đặt `cert-manager` và Cấu hình HTTPS TLS qua Cilium Ingress

```bash
# 2.1. Cấp địa chỉ LoadBalancer (192.168.67.200) cho Cilium Ingress qua L2 Announcement
kubectl apply -f cilium/lb-ippool.yaml

# 2.2. Cài đặt cert-manager (version v1.21.3) kèm CRDs
helm upgrade --install cert-manager jetstack/cert-manager \
  --version v1.21.3 \
  --namespace cert-manager \
  --create-namespace \
  --set crds.enabled=true
kubectl wait --for=condition=Available deployment --all -n cert-manager --timeout=120s

# 2.3. Tạo ClusterIssuer self-signed và 3 Ingress HTTPS (ingressClassName: cilium)
kubectl apply -f ingress/cluster-issuer.yaml
kubectl apply -f ingress/monitoring-ingress.yaml

# 2.4. Trỏ 3 tên miền vào /etc/hosts trên máy local
LB_IP=$(kubectl get svc -n kube-system cilium-ingress -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
echo "${LB_IP} grafana.lab3.local prometheus.lab3.local alertmanager.lab3.local" | sudo tee -a /etc/hosts

# Kiểm tra kết quả Câu 2 (cả 3 Certificates đều READY=True và 3 trang HTTPS phản hồi HTTP 200):
kubectl get clusterissuer
kubectl get ingress,certificate -n monitoring
curl -ksI https://grafana.lab3.local/login
curl -ksI https://prometheus.lab3.local/-/healthy
curl -ksI https://alertmanager.lab3.local/-/healthy
```

Ba giao diện Web truy cập qua HTTPS với mỗi giao diện một hostname riêng:
- **Grafana:** `https://grafana.lab3.local`
- **Prometheus:** `https://prometheus.lab3.local`
- **Alertmanager:** `https://alertmanager.lab3.local`

---

### 3. Triển khai Ứng dụng 3 Microservices & Thu thập Metrics với `ServiceMonitor`

```bash
# 3.1. Build 3 Docker Images và nạp vào containerd của cụm lab3
docker build -t docker.io/nt548-lab3/user-service:1.0 app/services/user-service
docker build -t docker.io/nt548-lab3/product-service:1.0 app/services/product-service
docker build -t docker.io/nt548-lab3/order-service:1.0 app/services/order-service

docker save docker.io/nt548-lab3/user-service:1.0 | docker exec -i lab3 ctr -n k8s.io images import -
docker save docker.io/nt548-lab3/product-service:1.0 | docker exec -i lab3 ctr -n k8s.io images import -
docker save docker.io/nt548-lab3/order-service:1.0 | docker exec -i lab3 ctr -n k8s.io images import -

# 3.2. Triển khai 3 Microservices (namespace 'app', named port 'http-metrics') và ServiceMonitor (label 'release: kube-prom')
kubectl apply -f app/k8s/microservices.yaml
kubectl wait --for=condition=Available deployment --all -n app --timeout=90s
kubectl apply -f monitoring/servicemonitor.yaml

# 3.3. Sinh lưu lượng HTTP mẫu và kiểm tra trạng thái Targets UP (6/6 endpoints UP)
NODE_IP=$(minikube ip -p lab3)
for i in $(seq 1 15); do curl -s "http://${NODE_IP}:30082/orders" >/dev/null; done
curl -s "http://${NODE_IP}:30082/orders" | python3 -m json.tool
```
- Mở `https://prometheus.lab3.local/targets` để xác nhận `serviceMonitor/monitoring/nt548-microservices-monitor/0` đạt trạng thái **`6/6 UP`**.

---

### 4. Tạo `PrometheusRule` & Cấu hình Alertmanager gửi cảnh báo qua Slack và Email

1. **Cập nhật Secret thật chứa Slack Webhook URL & Gmail App Password** (tuyệt đối không lưu trong `monitoring/values.yaml`):
   ```bash
   kubectl create secret generic alertmanager-credentials \
     --namespace monitoring \
     --from-literal=slack-webhook-url='https://hooks.slack.com/services/YOUR/REAL/WEBHOOK' \
     --from-literal=smtp-password='YOUR_REAL_GMAIL_APP_PASSWORD' \
     --dry-run=client -o yaml | kubectl apply -f -

   kubectl apply -f monitoring/prometheusrule.yaml
   helm upgrade kube-prom prometheus-community/kube-prometheus-stack \
     --version 96.2.1 \
     --namespace monitoring \
     -f monitoring/values.yaml
   ```
   Ba luật cảnh báo tùy chỉnh trong `monitoring/prometheusrule.yaml`:
   - `NT548MicroserviceDown` (`severity: critical`): Kích hoạt khi bất kỳ Deployment nào trong namespace `app` còn `0` replicas khả dụng trong `30s`.
   - `NT548HighHttp5xxErrorRate` (`severity: critical`): Kích hoạt khi tốc độ lỗi `HTTP 5xx` vượt `0.1 req/s` trong `20s`.
   - `NT548NodeHighCPUUsage` (`severity: warning`): Kích hoạt khi mức sử dụng CPU của Node vượt `85%` trong `1m`.

2. **Chủ động gây lỗi (Fault Injection) để minh chứng Alert chuyển sang `FIRING` và gửi thông báo:**
   ```bash
   # Kịch bản 1: Tắt toàn bộ Pod của product-service -> kích hoạt NT548MicroserviceDown
   kubectl scale deployment product-service -n app --replicas=0

   # Kịch bản 2: Gửi liên tiếp request lỗi HTTP 500 tới order-service -> kích hoạt NT548HighHttp5xxErrorRate
   NODE_IP=$(minikube ip -p lab3)
   for i in $(seq 1 35); do curl -s "http://${NODE_IP}:30082/simulate-error" >/dev/null; sleep 1; done

   # Kiểm tra bộ đếm thông báo gửi thành công trên Alertmanager (slack & email):
   curl -ks "https://alertmanager.lab3.local/metrics" | grep -E '^alertmanager_notifications_total\{integration="(slack|email)"\}'

   # Khôi phục lại dịch vụ sau khi chụp minh chứng (nhận thêm thông báo [RESOLVED]):
   kubectl scale deployment product-service -n app --replicas=2
   ```

---

### 5. Tự xây dựng 2 Grafana Dashboards dạng JSON & Nạp qua `ConfigMap`

```bash
# Triển khai ConfigMap chứa cả 2 file JSON (gắn label grafana_dashboard: "1" để Sidecar tự nạp)
kubectl apply -f dashboards/dashboards-configmap.yaml

# Sinh thêm lưu lượng thành công và lỗi để quan sát trực quan trên biểu đồ
NODE_IP=$(minikube ip -p lab3)
for i in $(seq 1 25); do curl -s "http://${NODE_IP}:30082/orders" >/dev/null; sleep 0.3; done
for i in $(seq 1 5);  do curl -s "http://${NODE_IP}:30082/simulate-error" >/dev/null; sleep 0.3; done
```

Truy cập kiểm tra trực tiếp 2 Dashboards tự thiết kế trên Grafana:
1. **Dashboard Tài nguyên & Pod theo Namespace** (có biến dropdown `$namespace`):
   - `https://grafana.lab3.local/d/nt548-k8s-namespace`
2. **Dashboard Ứng dụng Microservices** (5 panels: Replicas, HTTP Request Rate, HTTP Error Rate 4xx/5xx, Latency p95/avg, Status Code Breakdown):
   - `https://grafana.lab3.local/d/nt548-microservices-app`

### Dừng cụm Kubernetes sau khi hoàn tất kiểm thử Lab 3
```bash
minikube stop -p lab3
```
