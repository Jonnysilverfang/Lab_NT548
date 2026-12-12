# NT548 - Công nghệ DevOps và Ứng dụng

Repository lưu trữ mã nguồn các bài tập thực hành môn **Công nghệ DevOps và Ứng dụng (NT548)** — Khoa Mạng máy tính và Truyền thông, Trường Đại học Công nghệ Thông tin (UIT).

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

---

### 2. Cấu trúc thư mục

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

---

### 3. Yêu cầu chuẩn bị (Prerequisites)

1. Đã cài đặt **AWS CLI v2** và cấu hình thông tin xác thực:
   ```bash
   aws configure
   aws sts get-caller-identity
   ```
2. Đã cài đặt **Terraform** (`>= 1.5.0`):
   ```bash
   terraform -version
   ```

---

### 4. Hướng dẫn chạy phần Terraform (`lab1/terraform`)

#### Bước 1: Di chuyển vào thư mục và khởi tạo Modules
```bash
cd lab1/terraform
terraform init
```

#### Bước 2: Kiểm tra cú pháp và xem bản kế hoạch triển khai
```bash
terraform validate
MY_IP="$(curl -s https://checkip.amazonaws.com)/32"
terraform plan -var="allowed_ssh_cidr=${MY_IP}"
```

#### Bước 3: Triển khai hạ tầng lên AWS
```bash
terraform apply -var="allowed_ssh_cidr=${MY_IP}"
```
*(Nhập `yes` để xác nhận. Sau khi hoàn tất, Terraform tự động tạo khóa `lab1-tf-key.pem` với quyền `0400` và in ra các địa chỉ IP cùng câu lệnh SSH trong phần `Outputs`).*

#### Bước 4: Xóa toàn bộ hạ tầng sau khi kiểm thử (Tránh phát sinh chi phí NAT Gateway)
```bash
terraform destroy -var="allowed_ssh_cidr=${MY_IP}"
```

---

### 5. Hướng dẫn chạy phần CloudFormation (`lab1/cloudformation`)

#### Cách 1: Chạy tự động bằng Script (Triển khai đầy đủ kiến trúc Module / Nested Stacks)
Script `deploy.sh` sẽ tự động lấy IP hiện tại của máy bạn, tạo S3 bucket lưu trữ các module YAML con, tạo EC2 Key Pair `keylab1.pem`, chạy `aws cloudformation package` và `aws cloudformation deploy`:

```bash
cd lab1/cloudformation
chmod +x deploy.sh destroy.sh
./deploy.sh
```

Khi kiểm thử xong, xóa sạch toàn bộ Stack, Key Pair và S3 bucket bằng một lệnh:
```bash
./destroy.sh
```

#### Cách 2: Chạy thủ công từng lệnh AWS CLI
```bash
cd lab1/cloudformation

# 1. Tạo S3 bucket chứa template các module con & tạo SSH Key Pair
BUCKET_NAME="nt548-lab1-cfn-$(aws sts get-caller-identity --query Account --output text)"
MY_IP="$(curl -s https://checkip.amazonaws.com)/32"

aws s3 mb "s3://${BUCKET_NAME}" --region ap-southeast-1
aws ec2 create-key-pair --key-name keylab1 --region ap-southeast-1 \
  --query "KeyMaterial" --output text > keylab1.pem && chmod 400 keylab1.pem

# 2. Đóng gói các module lên S3 và triển khai Root Stack
aws cloudformation package \
  --template-file root.yaml \
  --s3-bucket "${BUCKET_NAME}" \
  --output-template-file packaged.yaml \
  --region ap-southeast-1

aws cloudformation deploy \
  --template-file packaged.yaml \
  --stack-name nt548-lab1-cfn \
  --region ap-southeast-1 \
  --parameter-overrides AllowedSshCidr="${MY_IP}" KeyName="keylab1"

# 3. Xem kết quả Outputs
aws cloudformation describe-stacks \
  --stack-name nt548-lab1-cfn \
  --region ap-southeast-1 \
  --query "Stacks[0].Outputs[*].[OutputKey,OutputValue]" \
  --output table
```

---

### 6. Các Test Cases kiểm chứng hạ tầng

Sau khi triển khai thành công (bằng Terraform hoặc CloudFormation), thực hiện 5 kịch bản kiểm thử sau để xác nhận từng dịch vụ hoạt động đúng thiết kế:

| Mã TC | Hạng mục kiểm tra | Cách thực hiện | Kết quả mong đợi |
| :--- | :--- | :--- | :--- |
| **TC01** | VPC, Subnets, Route Tables & Modules | Kiểm tra `Outputs` trên CLI và mục **VPC -> Resource Map** trên AWS Console. | Public Subnet định tuyến qua `IGW`; Private Subnet định tuyến qua `NAT Gateway`. |
| **TC02** | Bảo mật SSH vào Public EC2 | Chạy lệnh SSH vào Public EC2 từ máy người dùng:<br>`ssh -i <key>.pem ec2-user@<PUBLIC_EC2_IP>` | Kết nối SSH thành công từ đúng IP của người dùng (các IP khác bị chặn bởi `Public SG`). |
| **TC03** | Cô lập Private EC2 khỏi Internet | Từ máy cá nhân bên ngoài Internet, thử kết nối thẳng tới Private IP:<br>`ssh -o ConnectTimeout=5 ec2-user@<PRIVATE_EC2_IP>` | Kết nối bị từ chối / `Connection timed out` do Private EC2 không có Public IP. |
| **TC04** | Truy cập Private EC2 xuyên qua Public EC2 | Dùng SSH ProxyJump (`-J`) từ máy cá nhân nhảy qua Public EC2:<br>`ssh -i <key>.pem -J ec2-user@<PUBLIC_EC2_IP> ec2-user@<PRIVATE_EC2_IP>` | Đăng nhập SSH thành công vào bên trong máy `Private EC2`. |
| **TC05** | Kiểm tra kết nối Internet qua NAT Gateway | Đứng bên trong terminal của **Private EC2**, chạy:<br>`ping -c 4 8.8.8.8` và `curl -s https://checkip.amazonaws.com` | Ping thành công (`0% packet loss`) và IP trả về trùng khớp với **Public IP của NAT Gateway**. |
