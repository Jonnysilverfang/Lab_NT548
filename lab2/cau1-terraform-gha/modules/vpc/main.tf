resource "aws_vpc" "lab1_vpc" {
  #checkov:skip=CKV2_AWS_11:VPC Flow Logs skipped to avoid CloudWatch charges in lab environment
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags = {
    Name = "lab2-vpc"
  }
}

resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.lab1_vpc.id

  tags = {
    Name = "lab2-default-sg"
  }
}

resource "aws_internet_gateway" "lab1_igw" {
  vpc_id = aws_vpc.lab1_vpc.id

  tags = {
    Name = "lab2-igw"
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.lab1_vpc.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false

  tags = {
    Name = "lab2-public-subnet"
  }
}

resource "aws_subnet" "private" {
  vpc_id                  = aws_vpc.lab1_vpc.id
  cidr_block              = var.private_subnet_cidr
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false

  tags = {
    Name = "lab2-private-subnet"
  }
}

resource "aws_eip" "nat_eip" {
  domain = "vpc"

  tags = {
    Name = "lab2-nat-eip"
  }
}

resource "aws_nat_gateway" "nat_gw" {
  allocation_id = aws_eip.nat_eip.id
  subnet_id     = aws_subnet.public.id
  depends_on    = [aws_internet_gateway.lab1_igw]

  tags = {
    Name = "lab2-nat-gw"
  }
}

resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.lab1_vpc.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.lab1_igw.id
  }

  tags = {
    Name = "lab2-public-rt"
  }
}

resource "aws_route_table_association" "public_assoc" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public_rt.id
}

resource "aws_route_table" "private_rt" {
  vpc_id = aws_vpc.lab1_vpc.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat_gw.id
  }

  tags = {
    Name = "lab2-private-rt"
  }
}

resource "aws_route_table_association" "private_assoc" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private_rt.id
}
