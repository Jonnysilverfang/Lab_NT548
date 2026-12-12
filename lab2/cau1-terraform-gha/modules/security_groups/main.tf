resource "aws_security_group" "public_sg" {
  #checkov:skip=CKV_AWS_382:Outbound internet access required for OS updates and SSH jump
  #checkov:skip=CKV2_AWS_5:Attached cross-module to public_ec2 in module.ec2
  name        = "lab2-public-sg"
  description = "Allow SSH only from specific user IP"
  vpc_id      = var.vpc_id

  ingress {
    description = "Allow SSH from user IP"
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
    Name = "lab2-public-sg"
  }
}

resource "aws_security_group" "private_sg" {
  #checkov:skip=CKV_AWS_382:Outbound internet access via NAT Gateway required by lab specification
  #checkov:skip=CKV2_AWS_5:Attached cross-module to private_ec2 in module.ec2
  name        = "lab2-private-sg"
  description = "Allow SSH and ICMP only from Public EC2 SG"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Allow SSH from Public EC2 Security Group"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.public_sg.id]
  }

  ingress {
    description     = "Allow ICMP ping from Public EC2 Security Group"
    from_port       = -1
    to_port         = -1
    protocol        = "icmp"
    security_groups = [aws_security_group.public_sg.id]
  }

  egress {
    description = "Allow outbound traffic via NAT Gateway"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "lab2-private-sg"
  }
}
