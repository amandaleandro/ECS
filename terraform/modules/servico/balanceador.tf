resource "aws_lb" "principal" {
  name                       = var.nome
  load_balancer_type         = "application"
  subnets                    = var.subnets_publicas
  security_groups            = [aws_security_group.balanceador.id]
  drop_invalid_header_fields = true
  enable_deletion_protection = var.protegido
}

resource "aws_lb_target_group" "principal" {
  name        = var.nome
  vpc_id      = var.vpc_id
  port        = local.porta
  protocol    = "HTTP"
  target_type = "ip"

  # O padrão, de 300 s, faria cada deploy esperar 5 min por conexões ociosas.
  deregistration_delay = 30

  health_check {
    path                = "/healthz"
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

# Sem certificado, a porta 80 atende direto (laboratório). Com certificado, só redireciona.
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.principal.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = local.https ? "redirect" : "forward"
    target_group_arn = local.https ? null : aws_lb_target_group.principal.arn

    dynamic "redirect" {
      for_each = local.https ? [1] : []
      content {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }
  }
}

resource "aws_lb_listener" "https" {
  count = local.https ? 1 : 0

  load_balancer_arn = aws_lb.principal.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificado_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.principal.arn
  }
}

# --- Quem fala com quem: internet -> ALB -> tarefas -> endpoints. Nada além disso ---

resource "aws_security_group" "balanceador" {
  name        = "${var.nome}-alb"
  description = "Entrada publica do balanceador"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "balanceador" {
  for_each = toset(local.https ? ["80", "443"] : ["80"])

  security_group_id = aws_security_group.balanceador.id
  description       = "Clientes"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
}

resource "aws_vpc_security_group_egress_rule" "balanceador" {
  security_group_id            = aws_security_group.balanceador.id
  description                  = "Somente para as tarefas"
  referenced_security_group_id = aws_security_group.tarefas.id
  ip_protocol                  = "tcp"
  from_port                    = local.porta
  to_port                      = local.porta
}

resource "aws_security_group" "tarefas" {
  name        = "${var.nome}-tarefas"
  description = "Tarefas do ECS"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "tarefas" {
  security_group_id            = aws_security_group.tarefas.id
  description                  = "Somente do balanceador"
  referenced_security_group_id = aws_security_group.balanceador.id
  ip_protocol                  = "tcp"
  from_port                    = local.porta
  to_port                      = local.porta
}

resource "aws_vpc_security_group_egress_rule" "tarefas_endpoints" {
  security_group_id            = aws_security_group.tarefas.id
  description                  = "ECR e CloudWatch Logs"
  referenced_security_group_id = var.security_group_endpoints
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_security_group_egress_rule" "tarefas_s3" {
  security_group_id = aws_security_group.tarefas.id
  description       = "Camadas das imagens"
  prefix_list_id    = var.prefix_list_s3
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}
