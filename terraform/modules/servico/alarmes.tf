# Percentual, e não contagem: 50 erros em 100 requisições é grave, em 1 milhão não é.
resource "aws_cloudwatch_metric_alarm" "erros" {
  alarm_name          = "${var.nome}-erros-5xx"
  alarm_description   = "Mais de 2% de respostas 5xx. Durante um deploy, dispara rollback."
  comparison_operator = "GreaterThanThreshold"
  threshold           = 2
  evaluation_periods  = 2
  treat_missing_data  = "notBreaching" # o ALB não publica a métrica quando não há tráfego

  metric_query {
    id    = "taxa"
    label = "5xx (%)"
    # Abaixo de 20 requisições por minuto, um único erro já passaria de 2%.
    expression  = "IF(total >= 20, 100 * FILL(erros, 0) / total, 0)"
    return_data = true
  }

  metric_query {
    id = "erros"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_Target_5XX_Count"
      period      = 60
      stat        = "Sum"
      dimensions  = local.dimensoes
    }
  }

  metric_query {
    id = "total"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "RequestCount"
      period      = 60
      stat        = "Sum"
      dimensions  = local.dimensoes
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "latencia" {
  alarm_name          = "${var.nome}-latencia-p99"
  alarm_description   = "p99 acima do limite. Durante um deploy, dispara rollback."
  namespace           = "AWS/ApplicationELB"
  metric_name         = "TargetResponseTime"
  dimensions          = local.dimensoes
  extended_statistic  = "p99"
  period              = 60
  evaluation_periods  = 3
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.latencia_p99_segundos
  treat_missing_data  = "notBreaching"

  # Com pouca amostra, o p99 é só a requisição mais lenta.
  evaluate_low_sample_count_percentiles = "ignore"
}

locals {
  dimensoes = {
    LoadBalancer = aws_lb.principal.arn_suffix
    TargetGroup  = aws_lb_target_group.principal.arn_suffix
  }
}
