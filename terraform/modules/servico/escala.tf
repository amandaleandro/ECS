resource "aws_appautoscaling_target" "tarefas" {
  service_namespace  = "ecs"
  resource_id        = "service/${aws_ecs_cluster.principal.name}/${aws_ecs_service.principal.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  min_capacity       = var.tarefas.min
  max_capacity       = var.tarefas.max

  lifecycle {
    precondition {
      condition     = var.tarefas.min >= 2 && var.tarefas.min <= var.tarefas.max
      error_message = "Use min >= 2 (uma tarefa por zona) e min <= max."
    }
  }
}

resource "aws_appautoscaling_policy" "requisicoes" {
  name               = "requisicoes-por-tarefa"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.tarefas.service_namespace
  resource_id        = aws_appautoscaling_target.tarefas.resource_id
  scalable_dimension = aws_appautoscaling_target.tarefas.scalable_dimension

  target_tracking_scaling_policy_configuration {
    target_value       = var.requisicoes_por_minuto_por_tarefa
    scale_out_cooldown = 30
    scale_in_cooldown  = 300

    predefined_metric_specification {
      predefined_metric_type = "ALBRequestCountPerTarget"
      resource_label         = "${aws_lb.principal.arn_suffix}/${aws_lb_target_group.principal.arn_suffix}"
    }
  }
}
