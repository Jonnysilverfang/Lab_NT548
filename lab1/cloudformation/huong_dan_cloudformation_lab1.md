# Hướng dẫn Code AWS CloudFormation — Bài Tập Thực Hành 01 (NT548)

Để đối xứng hoàn toàn với phần Terraform và đáp ứng đúng yêu cầu **"Các dịch vụ phải được viết dưới dạng module"** của đề bài [NT548-BaiTapThucHanh-01.pdf](file:///home/nh4t/Documents/nam3-hk1/DEVOP-NT548/lab1/NT548-BaiTapThucHanh-01.pdf), trong CloudFormation cách viết chuẩn **Module** chính là tách thành các template YAML độc lập và ghép nối bằng **Nested Stacks (`AWS::CloudFormation::Stack`)** kết hợp lệnh `aws cloudformation package` & `deploy`.

---

## 1. So sánh tư duy Module: Terraform vs. CloudFormation

| Thành phần | Trong Terraform | Trong CloudFormation (YAML) |
| :--- | :--- | :--- |
| **Chia Module** | Thư mục con `modules/vpc`, gọi bằng `module "vpc" { source = "./modules/vpc" }` | File YAML riêng `modules/vpc.yaml`, gọi bằng `Type: AWS::CloudFormation::Stack` |
| **Biến đầu vào** | `variables.tf` (`var.vpc_cidr`) | Khối `Parameters:` (`!Ref VpcCidr`) |
| **Giá trị đầu ra** | `outputs.tf` (`module.vpc.vpc_id`) | Khối `Outputs:` (`!GetAtt VpcStack.Outputs.VpcId`) |
| **Lấy AMI mới nhất** | `data "aws_ami" "al2023"` | Tham số SSM có sẵn của AWS: `AWS::SSM::Parameter::Value<AWS::EC2::Image::Id>` |
| **Default Security Group** | `resource "aws_default_security_group"` | Thuộc tính `!GetAtt VPC.DefaultSecurityGroup` + gắn Ingress tự tham chiếu |
| **Quản lý State** | File `terraform.tfstate` (local hoặc S3) | AWS CloudFormation tự quản lý trực tiếp trên Cloud (xem trong tab **Stacks**) |

```mermaid
flowchart TD
    Root["root.yaml (Master Stack)"]
    S3[("S3 Bucket tạm\nLưu các template con khi package")]
    
    Root -. "aws cloudformation package" .-> S3
    Root -- "1. Nested Stack" --> VPC["modules/vpc.yaml\n(VPC, Subnets, IGW, Default SG, NAT GW, Route Tables)"]
    Root -- "2. Truyền VpcId" --> SG["modules/security-groups.yaml\n(Public EC2 SG & Private EC2 SG)"]
    Root -- "3. Truyền SubnetIds + SgIds" --> EC2["modules/ec2.yaml\n(Public EC2 & Private EC2 - AL2023 SSM)"]
```

> [!TIP]
> **Vì sao dùng Nested Stacks + `aws cloudformation package` là chuẩn nhất?**
> AWS CLI hỗ trợ truyền đường dẫn file trên máy tính (`TemplateURL: ./modules/vpc.yaml`) trong `root.yaml`. Khi chạy `aws cloudformation package`, CLI sẽ tự động upload 3 module con lên S3 và sinh ra file `packaged.yaml` để deploy toàn bộ hạ tầng chỉ bằng **1 lệnh duy nhất** và xóa sạch bằng **1 lệnh duy nhất**!

---

## 2. Cấu trúc thư mục CloudFormation

Bạn đặt song song với thư mục `terraform` trong `lab1/` để repo GitHub gọn gàng, rõ ràng:

```text
lab1/cloudformation/
├── root.yaml                  # Root Stack gọi và kết nối 3 Nested Stacks (Modules)
├── deploy.sh                  # Script tự động tạo KeyPair, đóng gói & triển khai
├── destroy.sh                 # Script tự động xóa Stack, KeyPair & dọn S3 bucket
└── modules/
    ├── vpc.yaml               # Module mạng: VPC, Subnets, IGW, Default SG, NAT GW, Route Tables
    ├── security-groups.yaml   # Module bảo mật: Public EC2 SG & Private EC2 SG
    └── ec2.yaml               # Module máy chủ: Public EC2 & Private EC2
```

Tạo khung thư mục:
```bash
mkdir -p /home/nh4t/Documents/nam3-hk1/DEVOP-NT548/lab1/cloudformation/modules
cd /home/nh4t/Documents/nam3-hk1/DEVOP-NT548/lab1/cloudformation
```

---

## 3. Viết code từng Module CloudFormation (YAML)

### Bước 3.1: Module Mạng — `modules/vpc.yaml`

Bao gồm: **VPC + Public/Private Subnets + Internet Gateway + Default Security Group (3đ)**, **NAT Gateway + EIP (1đ)**, và **Public/Private Route Tables (2đ)**.

> [!NOTE]
> Trong CloudFormation, mỗi khi tạo `AWS::EC2::VPC`, AWS tự động tạo sẵn **Default Security Group** (lấy ID qua `!GetAtt VPC.DefaultSecurityGroup`). Ta bổ sung resource `AWS::EC2::SecurityGroupIngress` gắn vào Default SG đó để chứng minh quản lý và kiểm soát Default SG đúng yêu cầu đề bài.

```yaml
AWSTemplateFormatVersion: "2010-09-09"
Description: "Module VPC: VPC, Public/Private Subnets, IGW, Default SG, NAT Gateway, Route Tables"

Parameters:
  ProjectName:
    Type: String
  VpcCidr:
    Type: String
  PublicSubnetCidr:
    Type: String
  PrivateSubnetCidr:
    Type: String
  AvailabilityZone:
    Type: AWS::EC2::AvailabilityZone::Name

Resources:
  # 1. VPC
  VPC:
    Type: AWS::EC2::VPC
    Properties:
      CidrBlock: !Ref VpcCidr
      EnableDnsSupport: true
      EnableDnsHostnames: true
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-vpc"

  # 2. Quản lý Default Security Group của VPC (cho phép nội bộ Default SG giao tiếp với nhau)
  DefaultSecurityGroupSelfIngress:
    Type: AWS::EC2::SecurityGroupIngress
    Properties:
      GroupId: !GetAtt VPC.DefaultSecurityGroup
      IpProtocol: "-1"
      SourceSecurityGroupId: !GetAtt VPC.DefaultSecurityGroup
      Description: "Managed self-referencing rule on VPC Default Security Group"

  # 3. Internet Gateway & gắn vào VPC
  InternetGateway:
    Type: AWS::EC2::InternetGateway
    Properties:
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-igw"

  VPCGatewayAttachment:
    Type: AWS::EC2::VPCGatewayAttachment
    Properties:
      VpcId: !Ref VPC
      InternetGatewayId: !Ref InternetGateway

  # 4. Public Subnet
  PublicSubnet:
    Type: AWS::EC2::Subnet
    Properties:
      VpcId: !Ref VPC
      CidrBlock: !Ref PublicSubnetCidr
      AvailabilityZone: !Ref AvailabilityZone
      MapPublicIpOnLaunch: true
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-public-subnet"

  # 5. Private Subnet
  PrivateSubnet:
    Type: AWS::EC2::Subnet
    Properties:
      VpcId: !Ref VPC
      CidrBlock: !Ref PrivateSubnetCidr
      AvailabilityZone: !Ref AvailabilityZone
      MapPublicIpOnLaunch: false
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-private-subnet"

  # 6. Elastic IP & NAT Gateway (đặt tại Public Subnet)
  NatEIP:
    Type: AWS::EC2::EIP
    DependsOn: VPCGatewayAttachment
    Properties:
      Domain: vpc
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-nat-eip"

  NatGateway:
    Type: AWS::EC2::NatGateway
    Properties:
      AllocationId: !GetAtt NatEIP.AllocationId
      SubnetId: !Ref PublicSubnet
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-nat-gw"

  # 7. Public Route Table -> Internet Gateway
  PublicRouteTable:
    Type: AWS::EC2::RouteTable
    Properties:
      VpcId: !Ref VPC
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-public-rt"

  PublicDefaultRoute:
    Type: AWS::EC2::Route
    DependsOn: VPCGatewayAttachment
    Properties:
      RouteTableId: !Ref PublicRouteTable
      DestinationCidrBlock: "0.0.0.0/0"
      GatewayId: !Ref InternetGateway

  PublicSubnetRouteTableAssociation:
    Type: AWS::EC2::SubnetRouteTableAssociation
    Properties:
      SubnetId: !Ref PublicSubnet
      RouteTableId: !Ref PublicRouteTable

  # 8. Private Route Table -> NAT Gateway
  PrivateRouteTable:
    Type: AWS::EC2::RouteTable
    Properties:
      VpcId: !Ref VPC
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-private-rt"

  PrivateDefaultRoute:
    Type: AWS::EC2::Route
    Properties:
      RouteTableId: !Ref PrivateRouteTable
      DestinationCidrBlock: "0.0.0.0/0"
      NatGatewayId: !Ref NatGateway

  PrivateSubnetRouteTableAssociation:
    Type: AWS::EC2::SubnetRouteTableAssociation
    Properties:
      SubnetId: !Ref PrivateSubnet
      RouteTableId: !Ref PrivateRouteTable

Outputs:
  VpcId:
    Description: "VPC ID"
    Value: !Ref VPC
  DefaultSecurityGroupId:
    Description: "VPC Default Security Group ID"
    Value: !GetAtt VPC.DefaultSecurityGroup
  PublicSubnetId:
    Description: "Public Subnet ID"
    Value: !Ref PublicSubnet
  PrivateSubnetId:
    Description: "Private Subnet ID"
    Value: !Ref PrivateSubnet
  NatGatewayPublicIp:
    Description: "Public IP of NAT Gateway"
    Value: !Ref NatEIP
```

---

### Bước 3.2: Module Bảo mật — `modules/security-groups.yaml`

Đáp ứng **2 điểm Security Groups**:
- `PublicEc2SecurityGroup`: Chỉ cho phép SSH (`TCP 22`) từ `AllowedSshCidr` (IP thật của bạn).
- `PrivateEc2SecurityGroup`: Chỉ cho phép SSH (`TCP 22`) và `ICMP` có `SourceSecurityGroupId: !Ref PublicEc2SecurityGroup`.

```yaml
AWSTemplateFormatVersion: "2010-09-09"
Description: "Module Security Groups: Public EC2 SG & Private EC2 SG"

Parameters:
  ProjectName:
    Type: String
  VpcId:
    Type: AWS::EC2::VPC::Id
  AllowedSshCidr:
    Type: String
    Description: "CIDR IP được phép SSH vào Public EC2 (ví dụ x.x.x.x/32)"

Resources:
  PublicEc2SecurityGroup:
    Type: AWS::EC2::SecurityGroup
    Properties:
      GroupName: !Sub "${ProjectName}-public-ec2-sg"
      GroupDescription: "Allow SSH (port 22) only from specific user IP"
      VpcId: !Ref VpcId
      SecurityGroupIngress:
        - IpProtocol: tcp
          FromPort: 22
          ToPort: 22
          CidrIp: !Ref AllowedSshCidr
          Description: "SSH from user IP only"
      SecurityGroupEgress:
        - IpProtocol: "-1"
          CidrIp: "0.0.0.0/0"
          Description: "Allow all outbound traffic"
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-public-ec2-sg"

  PrivateEc2SecurityGroup:
    Type: AWS::EC2::SecurityGroup
    Properties:
      GroupName: !Sub "${ProjectName}-private-ec2-sg"
      GroupDescription: "Allow SSH and ICMP only from Public EC2 Security Group"
      VpcId: !Ref VpcId
      SecurityGroupIngress:
        - IpProtocol: tcp
          FromPort: 22
          ToPort: 22
          SourceSecurityGroupId: !Ref PublicEc2SecurityGroup
          Description: "SSH from Public EC2 instance"
        - IpProtocol: icmp
          FromPort: -1
          ToPort: -1
          SourceSecurityGroupId: !Ref PublicEc2SecurityGroup
          Description: "ICMP Ping from Public EC2 instance"
      SecurityGroupEgress:
        - IpProtocol: "-1"
          CidrIp: "0.0.0.0/0"
          Description: "Allow outbound traffic via NAT Gateway"
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-private-ec2-sg"

Outputs:
  PublicSgId:
    Value: !Ref PublicEc2SecurityGroup
  PrivateSgId:
    Value: !Ref PrivateEc2SecurityGroup
```

---

### Bước 3.3: Module Máy chủ — `modules/ec2.yaml`

Đáp ứng **2 điểm EC2 Instances**. Điểm hay của CloudFormation là ta dùng kiểu tham số `AWS::SSM::Parameter::Value<AWS::EC2::Image::Id>` trỏ tới `/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64`, giúp CloudFormation **tự động lấy AMI Amazon Linux 2023 mới nhất trên mọi Region** mà không cần tra cứu AMI ID thủ công!

```yaml
AWSTemplateFormatVersion: "2010-09-09"
Description: "Module EC2: Public Bastion EC2 & Private EC2"

Parameters:
  ProjectName:
    Type: String
  InstanceType:
    Type: String
    Default: t3.micro
  KeyName:
    Type: AWS::EC2::KeyPair::KeyName
  PublicSubnetId:
    Type: AWS::EC2::Subnet::Id
  PrivateSubnetId:
    Type: AWS::EC2::Subnet::Id
  PublicSgId:
    Type: AWS::EC2::SecurityGroup::Id
  PrivateSgId:
    Type: AWS::EC2::SecurityGroup::Id
  LatestAmiId:
    Type: "AWS::SSM::Parameter::Value<AWS::EC2::Image::Id>"
    Default: "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"

Resources:
  PublicEc2Instance:
    Type: AWS::EC2::Instance
    Properties:
      ImageId: !Ref LatestAmiId
      InstanceType: !Ref InstanceType
      KeyName: !Ref KeyName
      NetworkInterfaces:
        - AssociatePublicIpAddress: true
          DeviceIndex: "0"
          SubnetId: !Ref PublicSubnetId
          GroupSet:
            - !Ref PublicSgId
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-public-ec2"

  PrivateEc2Instance:
    Type: AWS::EC2::Instance
    Properties:
      ImageId: !Ref LatestAmiId
      InstanceType: !Ref InstanceType
      KeyName: !Ref KeyName
      NetworkInterfaces:
        - AssociatePublicIpAddress: false
          DeviceIndex: "0"
          SubnetId: !Ref PrivateSubnetId
          GroupSet:
            - !Ref PrivateSgId
      Tags:
        - Key: Name
          Value: !Sub "${ProjectName}-private-ec2"

Outputs:
  PublicEc2Id:
    Value: !Ref PublicEc2Instance
  PublicEc2PublicIp:
    Value: !GetAtt PublicEc2Instance.PublicIp
  PrivateEc2Id:
    Value: !Ref PrivateEc2Instance
  PrivateEc2PrivateIp:
    Value: !GetAtt PrivateEc2Instance.PrivateIp
```

---

## 4. Viết Root Template kết nối 3 Modules (`root.yaml`)

File `root.yaml` đóng vai trò giống hệt `main.tf` + `variables.tf` + `outputs.tf` của Terraform:

```yaml
AWSTemplateFormatVersion: "2010-09-09"
Description: "NT548 Lab 01 - Master Stack orchestrating VPC, Security Groups, and EC2 Modules"

Parameters:
  ProjectName:
    Type: String
    Default: "nt548-lab1-cfn"
  VpcCidr:
    Type: String
    Default: "10.1.0.0/16"
  PublicSubnetCidr:
    Type: String
    Default: "10.1.1.0/24"
  PrivateSubnetCidr:
    Type: String
    Default: "10.1.2.0/24"
  AvailabilityZone:
    Type: AWS::EC2::AvailabilityZone::Name
    Default: "ap-southeast-2a"
  AllowedSshCidr:
    Type: String
    Description: "Public IP của người dùng (dạng x.x.x.x/32)"
  KeyName:
    Type: AWS::EC2::KeyPair::KeyName
    Description: "Tên EC2 KeyPair dùng để SSH"
  InstanceType:
    Type: String
    Default: "t3.micro"

Resources:
  # Module 1: VPC, Subnets, IGW, Default SG, NAT GW, Route Tables
  VpcModule:
    Type: AWS::CloudFormation::Stack
    Properties:
      TemplateURL: ./modules/vpc.yaml
      Parameters:
        ProjectName: !Ref ProjectName
        VpcCidr: !Ref VpcCidr
        PublicSubnetCidr: !Ref PublicSubnetCidr
        PrivateSubnetCidr: !Ref PrivateSubnetCidr
        AvailabilityZone: !Ref AvailabilityZone

  # Module 2: Security Groups
  SecurityGroupsModule:
    Type: AWS::CloudFormation::Stack
    Properties:
      TemplateURL: ./modules/security-groups.yaml
      Parameters:
        ProjectName: !Ref ProjectName
        VpcId: !GetAtt VpcModule.Outputs.VpcId
        AllowedSshCidr: !Ref AllowedSshCidr

  # Module 3: EC2 Instances
  Ec2Module:
    Type: AWS::CloudFormation::Stack
    Properties:
      TemplateURL: ./modules/ec2.yaml
      Parameters:
        ProjectName: !Ref ProjectName
        InstanceType: !Ref InstanceType
        KeyName: !Ref KeyName
        PublicSubnetId: !GetAtt VpcModule.Outputs.PublicSubnetId
        PrivateSubnetId: !GetAtt VpcModule.Outputs.PrivateSubnetId
        PublicSgId: !GetAtt SecurityGroupsModule.Outputs.PublicSgId
        PrivateSgId: !GetAtt SecurityGroupsModule.Outputs.PrivateSgId

Outputs:
  VpcId:
    Description: "VPC ID"
    Value: !GetAtt VpcModule.Outputs.VpcId
  DefaultSecurityGroupId:
    Description: "Default Security Group ID của VPC"
    Value: !GetAtt VpcModule.Outputs.DefaultSecurityGroupId
  NatGatewayPublicIp:
    Description: "Public IP của NAT Gateway"
    Value: !GetAtt VpcModule.Outputs.NatGatewayPublicIp
  PublicEc2Ip:
    Description: "Public IP của Public EC2"
    Value: !GetAtt Ec2Module.Outputs.PublicEc2PublicIp
  PrivateEc2Ip:
    Description: "Private IP của Private EC2"
    Value: !GetAtt Ec2Module.Outputs.PrivateEc2PrivateIp
  SshToPublicCommand:
    Description: "Lệnh SSH vào Public EC2"
    Value: !Sub "ssh -i ${KeyName}.pem ec2-user@${Ec2Module.Outputs.PublicEc2PublicIp}"
  SshJumpToPrivateCommand:
    Description: "Lệnh SSH ProxyJump xuyên qua Public EC2 vào Private EC2"
    Value: !Sub "ssh -i ${KeyName}.pem -J ec2-user@${Ec2Module.Outputs.PublicEc2PublicIp} ec2-user@${Ec2Module.Outputs.PrivateEc2PrivateIp}"
```

> [!TIP]
> Mình cố ý đặt dải mạng mặc định của CloudFormation là `10.1.0.0/16` (khác với `10.0.0.0/16` của Terraform) và tên prefix là `nt548-lab1-cfn`, để nếu bạn chạy song song cả Terraform lẫn CloudFormation cùng lúc trên AWS cũng **không bao giờ bị đụng tên hay trùng dải mạng**!

---

## 5. Script triển khai & dọn dẹp tự động bằng AWS CLI

Vì Nested Stacks cần 1 S3 Bucket để lưu 3 file module YAML và 1 EC2 Key Pair để lấy file `.pem` trên máy local, bạn viết 2 script nhỏ sau là tự động hóa 100%:

### 1. Script triển khai — `deploy.sh`
```bash
#!/usr/bin/env bash
set -euo pipefail

REGION="ap-southeast-2"
AZ="ap-southeast-2a"
STACK_NAME="nt548-lab1-cfn"
KEY_NAME="${STACK_NAME}-key"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET_NAME="${STACK_NAME}-templates-${ACCOUNT_ID}-${REGION}"
MY_IP="$(curl -s https://checkip.amazonaws.com)/32"

echo "==> [1/5] IP hiện tại của bạn: ${MY_IP}"

# Tạo S3 bucket chứa template modules (nếu chưa có)
echo "==> [2/5] Chuẩn bị S3 Bucket lưu Nested Stack templates: ${BUCKET_NAME}"
if ! aws s3api head-bucket --bucket "${BUCKET_NAME}" 2>/dev/null; then
  aws s3api create-bucket \
    --bucket "${BUCKET_NAME}" \
    --region "${REGION}" \
    --create-bucket-configuration LocationConstraint="${REGION}" >/dev/null
fi

# Tạo SSH Key Pair (nếu chưa có)
echo "==> [3/5] Chuẩn bị EC2 Key Pair: ${KEY_NAME}"
if ! aws ec2 describe-key-pairs --key-names "${KEY_NAME}" --region "${REGION}" >/dev/null 2>&1; then
  aws ec2 create-key-pair \
    --key-name "${KEY_NAME}" \
    --region "${REGION}" \
    --query "KeyMaterial" \
    --output text > "${KEY_NAME}.pem"
  chmod 400 "${KEY_NAME}.pem"
  echo "    Đã lưu khóa SSH tại ./${KEY_NAME}.pem"
fi

# Package các module con lên S3
echo "==> [4/5] Đóng gói Nested Templates (aws cloudformation package)..."
aws cloudformation package \
  --template-file root.yaml \
  --s3-bucket "${BUCKET_NAME}" \
  --output-template-file packaged.yaml \
  --region "${REGION}"

# Deploy Master Stack
echo "==> [5/5] Triển khai CloudFormation Stack: ${STACK_NAME}..."
aws cloudformation deploy \
  --template-file packaged.yaml \
  --stack-name "${STACK_NAME}" \
  --region "${REGION}" \
  --parameter-overrides \
      ProjectName="${STACK_NAME}" \
      AvailabilityZone="${AZ}" \
      AllowedSshCidr="${MY_IP}" \
      KeyName="${KEY_NAME}"

echo ""
echo "================ KẾT QUẢ OUTPUTS ================"
aws cloudformation describe-stacks \
  --stack-name "${STACK_NAME}" \
  --region "${REGION}" \
  --query "Stacks[0].Outputs[*].[OutputKey,OutputValue]" \
  --output table
```

### 2. Script xóa sạch hạ tầng — `destroy.sh`
```bash
#!/usr/bin/env bash
set -euo pipefail

REGION="ap-southeast-2"
STACK_NAME="nt548-lab1-cfn"
KEY_NAME="${STACK_NAME}-key"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET_NAME="${STACK_NAME}-templates-${ACCOUNT_ID}-${REGION}"

echo "==> [1/3] Xóa CloudFormation Stack: ${STACK_NAME} (đợi khoảng 2-3 phút)..."
aws cloudformation delete-stack --stack-name "${STACK_NAME}" --region "${REGION}"
aws cloudformation wait stack-delete-complete --stack-name "${STACK_NAME}" --region "${REGION}"

echo "==> [2/3] Xóa EC2 Key Pair: ${KEY_NAME}..."
aws ec2 delete-key-pair --key-name "${KEY_NAME}" --region "${REGION}" || true
rm -f "${KEY_NAME}.pem" packaged.yaml

echo "==> [3/3] Xóa S3 Bucket tạm: ${BUCKET_NAME}..."
aws s3 rb "s3://${BUCKET_NAME}" --force || true

echo "Đã xóa sạch toàn bộ tài nguyên CloudFormation (không phát sinh chi phí)!"
```

*(Nhớ thêm `*.pem` và `packaged.yaml` vào `.gitignore` để không lộ khóa khi push GitHub).*

---

## 6. Cách chạy và Kiểm thử (Test Cases cho phần CloudFormation)

### Bước 1: Kiểm tra cú pháp và chạy Deploy
```bash
cd /home/nh4t/Documents/nam3-hk1/DEVOP-NT548/lab1/cloudformation

# Validate từng module YAML với AWS CloudFormation API
aws cloudformation validate-template --template-body file://modules/vpc.yaml
aws cloudformation validate-template --template-body file://modules/security-groups.yaml
aws cloudformation validate-template --template-body file://modules/ec2.yaml
aws cloudformation validate-template --template-body file://root.yaml

# Cấp quyền thực thi và triển khai
chmod +x deploy.sh destroy.sh
./deploy.sh
```

### Bước 2: Chụp màn hình Test Cases cho Báo cáo
Sau khi `./deploy.sh` chạy xong và in bảng `OUTPUTS`, bạn chụp các minh chứng sau cho phần CloudFormation:

1. **TC01 — Kiểm tra kiến trúc Nested Stacks (Module) trên AWS Console:**
   - Mở **AWS Console -> CloudFormation -> Stacks**.
   - Bạn sẽ thấy **1 Root Stack** (`nt548-lab1-cfn`) và **3 Nested Stacks** mang nhãn `NESTED` tương ứng với `VpcModule`, `SecurityGroupsModule`, `Ec2Module` đều ở trạng thái `CREATE_COMPLETE`. Đây là ảnh minh chứng cực đẹp cho yêu cầu *"viết dưới dạng module"*!
2. **TC02 — Kiểm tra SSH vào Public EC2 từ IP được cấp phép:**
   - Copy lệnh `SshToPublicCommand` từ bảng Outputs:
     ```bash
     ssh -i nt548-lab1-cfn-key.pem ec2-user@<PUBLIC_EC2_IP>
     ```
3. **TC03 — Kiểm tra cô lập Private EC2 từ Internet:**
   - Từ máy của bạn chạy `ssh -o ConnectTimeout=5 ec2-user@<PRIVATE_EC2_IP>` -> Kết quả báo `Connection timed out`.
4. **TC04 — Kiểm tra SSH từ Public EC2 sang Private EC2:**
   - Copy lệnh `SshJumpToPrivateCommand` từ bảng Outputs:
     ```bash
     ssh -i nt548-lab1-cfn-key.pem -J ec2-user@<PUBLIC_EC2_IP> ec2-user@<PRIVATE_EC2_IP>
     ```
5. **TC05 — Kiểm tra Private EC2 ra Internet qua NAT Gateway:**
   - Bên trong máy Private EC2, chạy:
     ```bash
     ping -c 4 8.8.8.8
     curl -s https://checkip.amazonaws.com
     ```
   - Địa chỉ IP in ra khớp hoàn toàn với `NatGatewayPublicIp` trong bảng Outputs của CloudFormation!

### Bước 3: Xóa hạ tầng sau khi chụp ảnh báo cáo xong
```bash
./destroy.sh
```
