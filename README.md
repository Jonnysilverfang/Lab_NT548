# NT548 - Công nghệ DevOps và Ứng dụng

Repository lưu trữ mã nguồn các bài tập thực hành môn **Công nghệ DevOps và Ứng dụng (NT548)** — Khoa Mạng máy tính và Truyền thông, Trường Đại học Công nghệ Thông tin (UIT).

## Mục lục
- [Bài Tập Thực Hành 01: Quản lý hạ tầng AWS bằng Terraform & CloudFormation](#bài-tập-thực-hành-01-quản-lý-và-triển-khai-hạ-tầng-aws-bằng-terraform--cloudformation)
- [Bài Tập Thực Hành 02: Tự động hóa CI/CD Hạ tầng AWS & Microservices](#bài-tập-thực-hành-02-quản-lý-và-triển-khai-hạ-tầng-aws--microservices-với-github-actions-aws-codepipeline-và-jenkins)
  - [Câu 1: Terraform + Checkov + GitHub Actions](#câu-1-triển-khai-hạ-tầng-aws-với-terraform-checkov-và-github-actions)
  - [Câu 2: CloudFormation + cfn-lint + Taskcat + AWS CodePipeline](#câu-2-triển-khai-hạ-tầng-aws-với-cloudformation-cfn-lint-taskcat-và-aws-codepipeline)
  - [Câu 3: Microservices CI/CD với Jenkins, SonarQube, Trivy, Docker & Kubernetes](#câu-3-quản-lý-ci-cd-cho-ứng-dụng-microservices-với-jenkins-sonarqube-trivy-docker--kubernetes)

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
