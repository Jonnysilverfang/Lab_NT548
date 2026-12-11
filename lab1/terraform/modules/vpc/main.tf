resource "aws_vpc" "lab1_vpc" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags = {
    Name = "lab1-vpc"
  }
}

resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.lab1_vpc.id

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
    Name = "lab1-default-sg"
  }
}

resource "aws_internet_gateway" "lab1_igw" {
  vpc_id = aws_vpc.lab1_vpc.id

  tags = {
    Name = "lab1-igw"
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.lab1_vpc.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = true

  tags = {
    Name = "lab1-public-subnet"
  }
}

resource "aws_subnet" "private" {
  vpc_id                  = aws_vpc.lab1_vpc.id
  cidr_block              = var.private_subnet_cidr
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false

  tags = {
    Name = "lab1-private-subnet"
  }
}


resource "aws_eip" "nat_eip" {
  domain = "vpc"

  tags = {
    Name = "lab1-nat-eip"
  }
}

resource "aws_nat_gateway" "nat_gw" {
  allocation_id = aws_eip.nat_eip.id
  subnet_id     = aws_subnet.public.id
  depends_on    = [aws_internet_gateway.lab1_igw]

  tags = {
    Name = "lab1-nat-gw"
  }
}




resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.lab1_vpc.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.lab1_igw.id
  }

  tags = {
    Name = "lab1-rt"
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
    Name = "lab1-private-rt"
  }
}

resource "aws_route_table_association" "private_assoc" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private_rt.id
}
