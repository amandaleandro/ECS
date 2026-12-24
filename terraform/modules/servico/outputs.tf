output "endereco" {
  value = "${local.https ? "https" : "http"}://${aws_lb.principal.dns_name}"
}

output "task_definition_em_uso" {
  value = aws_ecs_service.principal.task_definition
}
