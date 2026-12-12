output "vpc_id" {
  value = aws_vpc.lab1_vpc.id
}

output "public_subnet_id" {
  value = aws_subnet.public.id
}

output "private_subnet_id" {
  value = aws_subnet.private.id
}

output "nat_gateway_ip" {
  value = aws_eip.nat_eip.public_ip
}
