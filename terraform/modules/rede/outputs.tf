output "vpc_id" {
  value = aws_vpc.principal.id
}

output "subnets_publicas" {
  value = aws_subnet.publica[*].id
}

output "subnets_privadas" {
  value = aws_subnet.privada[*].id
}

output "security_group_endpoints" {
  value = aws_security_group.endpoints.id
}

output "prefix_list_s3" {
  value = aws_vpc_endpoint.s3.prefix_list_id
}
