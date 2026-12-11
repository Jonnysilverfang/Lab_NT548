# Hướng dẫn Code Terraform — Bài Tập Thực Hành 01 (NT548)

Tài liệu này hướng dẫn bạn từng bước xây dựng mã nguồn **Terraform dạng Module** đáp ứng đầy đủ 10/10 điểm yêu cầu trong đề bài [NT548-BaiTapThucHanh-01.pdf](file:///home/nh4t/Documents/nam3-hk1/DEVOP-NT548/lab1/NT548-BaiTapThucHanh-01.pdf), kèm theo kịch bản **Test Cases** để chụp màn hình đưa vào báo cáo.

---

## 1. Phân tích yêu cầu & Kiến trúc hạ tầng

Theo đề bài, toàn bộ dịch vụ phải được **viết dưới dạng Module** và đảm bảo an toàn bảo mật:

| Hạng mục | Điểm | Chi tiết triển khai trong Terraform |
| :--- | :---: | :--- |
| **VPC** | **3đ** | 1 VPC (`10.0.0.0/16`), 1 Public Subnet (`10.0.1.0/24`), 1 Private Subnet (`10.0.2.0/24`), 1 Internet Gateway (`aws_internet_gateway`), quản lý Default Security Group (`aws_default_security_group` khóa chặt mặc định để bảo mật). |
| **Route Tables** | **2đ** | **Public RT**: `0.0.0.0/0` -> Internet Gateway (gắn vào Public Subnet).<br>**Private RT**: `0.0.0.0/0` -> NAT Gateway (gắn vào Private Subnet). |
| **NAT Gateway** | **1đ** | 1 Elastic IP (`aws_eip`) + 1 NAT Gateway đặt tại **Public Subnet** để Private Subnet đi ra Internet tải gói tin mà bên ngoài không kết nối ngược vào được. |
| **Security Groups** | **2đ** | **Public EC2 SG**: Chỉ mở SSH (`port 22`) từ IP thật của bạn (`my_ip/32`).<br>**Private EC2 SG**: Chỉ mở SSH (`port 22`) và ICMP (`ping`) có nguồn từ **Public EC2 Security Group ID** (không mở ra `0.0.0.0/0`). |
| **EC2 Instances** | **2đ** | **Public EC2 (Bastion Host)**: Có Public IP, đặt ở Public Subnet.<br>**Private EC2**: Không có Public IP, đặt ở Private Subnet, chỉ SSH được từ Public EC2. Tự động tạo SSH Key Pair bằng Terraform. |

```mermaid
flowchart LR
    User["Máy của bạn (Your IP/32)"] -- "SSH :22" --> IGW["Internet Gateway"]
    
    subgraph VPC ["AWS VPC (10.0.0.0/16)"]
        IGW <--> PubRT["Public Route Table"]
        
        subgraph PubSub ["Public Subnet (10.0.1.0/24)"]
            PubEC2["Public EC2 (Bastion)\nSG: Chỉ nhận SSH từ Your IP"]
            NAT["NAT Gateway + Elastic IP"]
        end
        
        PubRT --- PubSub
        NAT <--> PrivRT["Private Route Table"]
        
        subgraph PrivSub ["Private Subnet (10.0.2.0/24)"]
            PrivEC2["Private EC2\nSG: Chỉ nhận SSH/ICMP từ Public SG"]
        end
        
        PrivRT --- PrivSub
        PubEC2 -- "SSH :22 (Bastion Jump)" --> PrivEC2
    end
    
    NAT -- "Outbound Internet (apt/ping)" --> IGW
```

> [!CAUTION]
> **Lưu ý chi phí AWS:** `NAT Gateway` và `Elastic IP` có tính phí theo giờ (~$0.045–$0.059/giờ). Ngay sau khi chạy test và chụp ảnh báo cáo xong, bạn **bắt buộc chạy `terraform destroy`** để xóa sạch hạ tầng, tránh tốn tiền AWS!

---

## 2. Cấu trúc thư mục chuẩn Module

Đề bài yêu cầu *"Các dịch vụ phải được viết dưới dạng module"*. Bạn hãy tổ chức thư mục trong `lab1/terraform/` gồm **3 module độc lập** (`vpc`, `security_groups`, `ec2`) như sau:

```text
lab1/terraform/
├── providers.tf               # Khai báo AWS provider & phiên bản Terraform
├── variables.tf               # Biến đầu vào của Root module
├── main.tf                    # Gọi và kết nối 3 modules: vpc, security_groups, ec2
├── outputs.tf                 # Xuất IP, VPC ID, lệnh SSH mẫu để test nhanh
├── terraform.tfvars           # Giá trị cấu hình thực tế (Region, CIDR, IP của bạn)
├── .gitignore                 # Không đẩy state và file key .pem lên GitHub!
└── modules/
    ├── vpc/                   # Module mạng: VPC, Subnets, IGW, Default SG, NAT GW, Route Tables
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── security_groups/       # Module bảo mật: Public EC2 SG & Private EC2 SG
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    └── ec2/                   # Module máy chủ: Key Pair, AMI Ubuntu/Amazon Linux, Public & Private EC2
        ├── main.tf
        ├── variables.tf
        └── outputs.tf
```

Tạo nhanh khung thư mục trên máy:
```bash
mkdir -p /home/nh4t/Documents/nam3-hk1/DEVOP-NT548/lab1/terraform/modules/{vpc,security_groups,ec2}
cd /home/nh4t/Documents/nam3-hk1/DEVOP-NT548/lab1/terraform
```

---

## 3. Viết code từng Module

### Bước 3.1: Module `vpc` (`modules/vpc/`)

Module này bao trọn 3 phần điểm đầu tiên: **VPC + Subnets + IGW + Default SG (3đ)**, **NAT Gateway (1đ)**, và **Route Tables (2đ)**.

#### 1. File `modules/vpc/variables.tf`
```hcl
variable "project_name" {
  description = "Tên project dùng để gắn tag cho tài nguyên"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block cho VPC"
  type        = string
}

variable "public_subnet_cidr" {
  description = "CIDR block cho Public Subnet"
  type        = string
}

variable "private_subnet_cidr" {
  description = "CIDR block cho Private Subnet"
  type        = string
}

variable "availability_zone" {
  description = "Availability Zone triển khai Subnets"
  type        = string
}
```

#### 2. File `modules/vpc/main.tf`
```hcl
# 1. Tạo VPC
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.project_name}-vpc"
  }
}

# 2. Quản lý Default Security Group của VPC (theo yêu cầu đề bài)
# Best practice bảo mật: thu hồi rule mặc định để ép các EC2 phải dùng SG riêng biệt
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.this.id

  ingress {
    protocol  = -1
    self      = true
    from_port = 0
    to_port   = 0
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-default-sg"
  }
}

# 3. Tạo Internet Gateway gắn vào VPC
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}

# 4. Tạo Public Subnet
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.project_name}-public-subnet"
  }
}

# 5. Tạo Private Subnet
resource "aws_subnet" "private" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = var.private_subnet_cidr
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-private-subnet"
  }
}

# 6. Tạo Elastic IP và NAT Gateway (đặt trong Public Subnet)
resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "${var.project_name}-nat-eip"
  }
}

resource "aws_nat_gateway" "this" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public.id

  tags = {
    Name = "${var.project_name}-nat-gw"
  }

  depends_on = [aws_internet_gateway.this]
}

# 7. Public Route Table -> định tuyến ra Internet Gateway
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = {
    Name = "${var.project_name}-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# 8. Private Route Table -> định tuyến ra NAT Gateway
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this.id
  }

  tags = {
    Name = "${var.project_name}-private-rt"
  }
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}
```

#### 3. File `modules/vpc/outputs.tf`
```hcl
output "vpc_id" {
  value = aws_vpc.this.id
}

output "public_subnet_id" {
  value = aws_subnet.public.id
}

output "private_subnet_id" {
  value = aws_subnet.private.id
}

output "nat_gateway_ip" {
  value = aws_eip.nat.public_ip
}
```

---

### Bước 3.2: Module `security_groups` (`modules/security_groups/`)

Điểm ăn tiền của phần này (**2 điểm**) là:
1. **Public SG**: Không dùng `0.0.0.0/0` cho port 22 mà giới hạn đúng `allowed_ssh_cidr` (ví dụ `1.2.3.4/32` — IP máy bạn).
2. **Private SG**: Tham chiếu trực tiếp `security_groups = [aws_security_group.public_ec2.id]`, nghĩa là **chỉ gói tin xuất phát từ Public EC2 mới được đi vào Private EC2**.

#### 1. File `modules/security_groups/variables.tf`
```hcl
variable "project_name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "allowed_ssh_cidr" {
  description = "IP của người dùng được phép SSH vào Public EC2 (dạng x.x.x.x/32)"
  type        = string
}
```

#### 2. File `modules/security_groups/main.tf`
```hcl
# Security Group cho Public EC2
resource "aws_security_group" "public_ec2" {
  name        = "${var.project_name}-public-ec2-sg"
  description = "Allow SSH only from specific user IP"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH from user IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-public-ec2-sg"
  }
}

# Security Group cho Private EC2
resource "aws_security_group" "private_ec2" {
  name        = "${var.project_name}-private-ec2-sg"
  description = "Allow SSH and ICMP only from Public EC2 Security Group"
  vpc_id      = var.vpc_id

  ingress {
    description     = "SSH from Public EC2 instance"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.public_ec2.id]
  }

  ingress {
    description     = "ICMP Ping from Public EC2 instance for testing"
    from_port       = -1
    to_port         = -1
    protocol        = "icmp"
    security_groups = [aws_security_group.public_ec2.id]
  }

  egress {
    description = "Allow all outbound traffic (via NAT Gateway)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-private-ec2-sg"
  }
}
```

#### 3. File `modules/security_groups/outputs.tf`
```hcl
output "public_sg_id" {
  value = aws_security_group.public_ec2.id
}

output "private_sg_id" {
  value = aws_security_group.private_ec2.id
}
```

---

### Bước 3.3: Module `ec2` (`modules/ec2/`)

Module này tự động tìm **AMI Amazon Linux 2023 mới nhất** (hoạt động trên mọi AWS Region mà không sợ sai mã AMI cứng), đồng thời tự sinh khóa SSH `.pem` ngay trên máy bạn để SSH thuận tiện.

#### 1. File `modules/ec2/variables.tf`
```hcl
variable "project_name" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "public_subnet_id" {
  type = string
}

variable "private_subnet_id" {
  type = string
}

variable "public_sg_id" {
  type = string
}

variable "private_sg_id" {
  type = string
}

variable "private_key_path" {
  description = "Đường dẫn lưu file SSH private key trên máy local"
  type        = string
}
```

#### 2. File `modules/ec2/main.tf`
```hcl
# Tự động lấy AMI Amazon Linux 2023 mới nhất trên region hiện tại
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Tạo cặp khóa RSA 4096-bit cho SSH
resource "tls_private_key" "ssh_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "this" {
  key_name   = "${var.project_name}-key"
  public_key = tls_private_key.ssh_key.public_key_openssh
}

# Lưu private key ra máy local với quyền chuẩn 0400
resource "local_sensitive_file" "private_key" {
  content         = tls_private_key.ssh_key.private_key_pem
  filename        = var.private_key_path
  file_permission = "0400"
}

# Public EC2 Instance (Bastion Host)
resource "aws_instance" "public" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.instance_type
  subnet_id                   = var.public_subnet_id
  vpc_security_group_ids      = [var.public_sg_id]
  key_name                    = aws_key_pair.this.key_name
  associate_public_ip_address = true

  tags = {
    Name = "${var.project_name}-public-ec2"
  }
}

# Private EC2 Instance
resource "aws_instance" "private" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.instance_type
  subnet_id                   = var.private_subnet_id
  vpc_security_group_ids      = [var.private_sg_id]
  key_name                    = aws_key_pair.this.key_name
  associate_public_ip_address = false

  tags = {
    Name = "${var.project_name}-private-ec2"
  }
}
```

#### 3. File `modules/ec2/outputs.tf`
```hcl
output "public_ec2_id" {
  value = aws_instance.public.id
}

output "public_ec2_public_ip" {
  value = aws_instance.public.public_ip
}

output "private_ec2_id" {
  value = aws_instance.private.id
}

output "private_ec2_private_ip" {
  value = aws_instance.private.private_ip
}
```

---

## 4. Viết Root Module kết nối toàn bộ hệ thống (`lab1/terraform/`)

### 1. File `providers.tf`
*(AWS CLI trên máy bạn hiện đang cấu hình region `ap-southeast-2` — Sydney, nên mình để mặc định khớp luôn).*
```hcl
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}
```

### 2. File `variables.tf`
```hcl
variable "aws_region" {
  description = "AWS Region triển khai hạ tầng"
  type        = string
  default     = "ap-southeast-2"
}

variable "availability_zone" {
  description = "Availability Zone cho các Subnet"
  type        = string
  default     = "ap-southeast-2a"
}

variable "project_name" {
  description = "Tiền tố đặt tên cho các tài nguyên"
  type        = string
  default     = "nt548-lab1"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  type    = string
  default = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  type    = string
  default = "10.0.2.0/24"
}

variable "allowed_ssh_cidr" {
  description = "Public IP của máy bạn kèm /32 (lấy bằng lệnh: curl -s ifconfig.me)"
  type        = string
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}
```

### 3. File `main.tf`
```hcl
module "vpc" {
  source = "./modules/vpc"

  project_name        = var.project_name
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidr  = var.public_subnet_cidr
  private_subnet_cidr = var.private_subnet_cidr
  availability_zone   = var.availability_zone
}

module "security_groups" {
  source = "./modules/security_groups"

  project_name     = var.project_name
  vpc_id           = module.vpc.vpc_id
  allowed_ssh_cidr = var.allowed_ssh_cidr
}

module "ec2" {
  source = "./modules/ec2"

  project_name      = var.project_name
  instance_type     = var.instance_type
  public_subnet_id  = module.vpc.public_subnet_id
  private_subnet_id = module.vpc.private_subnet_id
  public_sg_id      = module.security_groups.public_sg_id
  private_sg_id     = module.security_groups.private_sg_id
  private_key_path  = "${path.module}/${var.project_name}-key.pem"
}
```

### 4. File `outputs.tf`
```hcl
output "vpc_id" {
  description = "ID của VPC vừa tạo"
  value       = module.vpc.vpc_id
}

output "nat_gateway_public_ip" {
  description = "Public IP của NAT Gateway"
  value       = module.vpc.nat_gateway_ip
}

output "public_ec2_ip" {
  description = "Public IP của Public EC2"
  value       = module.ec2.public_ec2_public_ip
}

output "private_ec2_ip" {
  description = "Private IP của Private EC2"
  value       = module.ec2.private_ec2_private_ip
}

output "ssh_to_public_command" {
  description = "Lệnh SSH vào Public EC2"
  value       = "ssh -i ${var.project_name}-key.pem ec2-user@${module.ec2.public_ec2_public_ip}"
}

output "ssh_jump_to_private_command" {
  description = "Lệnh SSH xuyên qua Public EC2 (ProxyJump) vào thẳng Private EC2"
  value       = "ssh -i ${var.project_name}-key.pem -J ec2-user@${module.ec2.public_ec2_public_ip} ec2-user@${module.ec2.private_ec2_private_ip}"
}
```

### 5. File `.gitignore` *(Rất quan trọng khi nộp lên GitHub)*
> [!WARNING]
> Tuyệt đối không commit file `.tfstate` hoặc `.pem` lên GitHub Public vì lộ khóa bảo mật!

```gitignore
.terraform/
*.tfstate
*.tfstate.*
crash.log
*.tfvars
*.pem
```
*(Mẹo: Bạn nên tạo thêm 1 file `terraform.tfvars.example` để đưa lên GitHub làm mẫu hướng dẫn trong `README.md`).*

---

## 5. Quy trình chạy lệnh triển khai

**Bước 1: Lấy địa chỉ IP Public hiện tại của máy bạn và tạo `terraform.tfvars`**
```bash
cd /home/nh4t/Documents/nam3-hk1/DEVOP-NT548/lab1/terraform
MY_IP=$(curl -s https://checkip.amazonaws.com)
echo "allowed_ssh_cidr = \"${MY_IP}/32\"" > terraform.tfvars
cat terraform.tfvars
```

**Bước 2: Khởi tạo và kiểm tra cú pháp**
```bash
terraform init
terraform fmt -recursive
terraform validate
```

**Bước 3: Xem trước bản thiết kế (Plan) và triển khai (Apply)**
```bash
terraform plan
terraform apply
```
*(Gõ `yes` khi được hỏi. Quá trình tạo NAT Gateway thường mất khoảng 1.5 – 2 phút).*

---

## 6. Bộ Test Cases kiểm thử dịch vụ (Đưa vào Báo cáo & README)

Đề bài lưu ý: **"Phải có các test cases để kiểm tra từng dịch vụ được triển khai thành công."** Bạn hãy thực hiện và chụp màn hình 5 Test Cases sau:

| Mã TC | Mục tiêu kiểm thử | Cách thực hiện (Lệnh test) | Kết quả kỳ vọng (Pass) |
| :--- | :--- | :--- | :--- |
| **TC01** | Kiểm tra VPC, Subnets, Route Tables, NAT GW | Chạy `terraform output` & mở AWS Console (VPC -> Resource Map) | Hiển thị đúng sơ đồ: Public Subnet nối IGW, Private Subnet nối NAT GW. |
| **TC02** | Bảo mật SSH vào Public EC2 từ đúng IP của bạn | Chạy lệnh từ `terraform output ssh_to_public_command`:<br>`ssh -i nt548-lab1-key.pem ec2-user@<PUBLIC_IP>` | Đăng nhập SSH thành công vào Public EC2. (Nếu thử đổi mạng/4G khác IP -> bị chặn Timeout). |
| **TC03** | Chặn truy cập trực tiếp vào Private EC2 từ bên ngoài | Từ máy cá nhân, thử `ping <PRIVATE_IP>` hoặc `ssh ec2-user@<PRIVATE_IP>` | Không thể kết nối (vì không có Public IP và nằm trong Private Subnet). |
| **TC04** | Truy cập Private EC2 từ Public EC2 (SSH ProxyJump / Agent) | Chạy lệnh từ `terraform output ssh_jump_to_private_command`:<br>`ssh -i nt548-lab1-key.pem -J ec2-user@<PUBLIC_IP> ec2-user@<PRIVATE_IP>` | Kết nối SSH thành công vào máy Private EC2 thông qua Bastion Public EC2. |
| **TC05** | Kiểm tra NAT Gateway trên Private EC2 | Đang ở bên trong terminal của **Private EC2**, chạy:<br>1. `ping -c 4 8.8.8.8`<br>2. `curl -s https://checkip.amazonaws.com` | 1. Ping ra Internet thành công (`0% packet loss`).<br>2. Địa chỉ IP trả về trùng khớp với **`nat_gateway_public_ip`**! |

---

## 7. Dọn dẹp tài nguyên sau khi hoàn tất

Sau khi chụp đủ ảnh cho báo cáo Word:
```bash
terraform destroy
```
Gõ `yes` để Terraform xóa toàn bộ EC2, NAT Gateway, Elastic IP và VPC.
