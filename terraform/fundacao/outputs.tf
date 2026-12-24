output "registro" {
  description = "Variável REGISTRO no GitHub."
  value       = aws_ecr_repository.imagens.repository_url
}

output "role_publicar" {
  description = "Variável ROLE_PUBLICAR no GitHub."
  value       = aws_iam_role.publicar.arn
}
