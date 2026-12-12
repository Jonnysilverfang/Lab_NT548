output "vpc_id" {
  value = module.vpc.vpc_id
}

output "nat_gateway_ip" {
  value = module.vpc.nat_gateway_ip
}

output "public_ec2_ip" {
  value = module.ec2.public_ec2_ip
}

output "private_ec2_ip" {
  value = module.ec2.private_ec2_ip
}

output "ssh_public_cmd" {
  value = "ssh -i lab1-tf-key.pem ec2-user@${module.ec2.public_ec2_ip}"
}

output "ssh_private_jump_cmd" {
  value = "ssh -i lab1-tf-key.pem -J ec2-user@${module.ec2.public_ec2_ip} ec2-user@${module.ec2.private_ec2_ip}"
}
