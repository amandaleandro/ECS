data "aws_region" "atual" {}

locals {
  porta = 8080
  https = var.certificado_arn != null
}

# --- Execução ---

resource "aws_ecs_cluster" "principal" {
  name = var.nome

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

resource "aws_ecs_cluster_capacity_providers" "principal" {
  cluster_name       = aws_ecs_cluster.principal.name
  capacity_providers = ["FARGATE", "FARGATE_SPOT"]
}

resource "aws_cloudwatch_log_group" "tarefas" {
  name              = "/ecs/${var.nome}"
  retention_in_days = 30 # o padrão da AWS é guardar, e cobrar, para sempre
}

resource "aws_ecs_task_definition" "principal" {
  family                   = var.nome
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memoria
  execution_role_arn       = aws_iam_role.execucao.arn
  task_role_arn            = aws_iam_role.tarefa.arn

  # Revisões antigas continuam ativas: são elas que tornam o rollback possível.
  skip_destroy = true

  container_definitions = jsonencode([{
    name      = "api"
    image     = var.imagem_inicial
    essential = true

    portMappings = [{ containerPort = local.porta, protocol = "tcp" }]
    environment  = [{ name = "VERSAO", value = "inicial" }]

    readonlyRootFilesystem = true
    stopTimeout            = 30 # a aplicação drena em até 25 s

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.tarefas.name
        awslogs-region        = data.aws_region.atual.region
        awslogs-stream-prefix = "api"
        # Se o CloudWatch travar, perde-se log em vez de travar a aplicação.
        mode            = "non-blocking"
        max-buffer-size = "4m"
      }
    }
  }])
}

resource "aws_ecs_service" "principal" {
  name            = var.nome
  cluster         = aws_ecs_cluster.principal.id
  task_definition = aws_ecs_task_definition.principal.arn
  desired_count   = var.tarefas.min

  # As tarefas mínimas ficam em capacidade garantida. Só o excedente do autoscaling
  # vai para Spot, que é mais barato mas pode ser retirado com 2 min de aviso.
  capacity_provider_strategy {
    capacity_provider = "FARGATE"
    base              = var.tarefas.min
    weight            = 0
  }

  capacity_provider_strategy {
    capacity_provider = "FARGATE_SPOT"
    weight            = 1
  }

  # O provider recusa mudanças na estratégia acima (por exemplo, no mínimo de tarefas)
  # sem isto. Só tem efeito quando o serviço já seria alterado.
  force_new_deployment = true

  # Sobe as novas antes de tirar as antigas: nunca abaixo da capacidade atual.
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  health_check_grace_period_seconds  = 30
  availability_zone_rebalancing      = "ENABLED"

  # Pega a versão que não sobe.
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  # Pega a versão que sobe saudável e falha com o cliente.
  alarms {
    enable   = true
    rollback = true
    alarm_names = [
      aws_cloudwatch_metric_alarm.erros.alarm_name,
      aws_cloudwatch_metric_alarm.latencia.alarm_name,
    ]
  }

  network_configuration {
    subnets          = var.subnets_privadas
    security_groups  = [aws_security_group.tarefas.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.principal.arn
    container_name   = "api"
    container_port   = local.porta
  }

  lifecycle {
    # O Terraform é dono da forma, o pipeline é dono da versão e o autoscaling, da
    # quantidade. Sem isto, um apply desfaria o último deploy (ADR 003).
    ignore_changes = [task_definition, desired_count]
  }

  depends_on = [
    aws_lb_listener.http,
    aws_ecs_cluster_capacity_providers.principal,
  ]
}

# --- Identidades ---

locals {
  confianca_ecs = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

# Usada pelo Fargate para baixar a imagem e gravar log, antes de a aplicação existir.
resource "aws_iam_role" "execucao" {
  name               = "${var.nome}-execucao"
  assume_role_policy = local.confianca_ecs
}

resource "aws_iam_role_policy_attachment" "execucao" {
  role       = aws_iam_role.execucao.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Usada pelo código. Sem permissão nenhuma, porque ele não chama a AWS.
resource "aws_iam_role" "tarefa" {
  name               = "${var.nome}-tarefa"
  assume_role_policy = local.confianca_ecs
}
