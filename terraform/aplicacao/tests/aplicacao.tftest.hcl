# Provider simulado: roda sem conta na AWS.
mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }
  mock_data "aws_availability_zones" {
    defaults = { names = ["us-east-1a", "us-east-1b", "us-east-1c"] }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/r" }
  }
  mock_resource "aws_lb" {
    defaults = {
      arn        = "arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/app/pedidos-api/1"
      arn_suffix = "app/pedidos-api/1"
      dns_name   = "alb.exemplo"
    }
  }
  mock_resource "aws_lb_target_group" {
    defaults = {
      arn        = "arn:aws:elasticloadbalancing:us-east-1:123456789012:targetgroup/pedidos-api/1"
      arn_suffix = "targetgroup/pedidos-api/1"
    }
  }
  mock_resource "aws_lb_listener" {
    defaults = { arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/pedidos-api/1/1" }
  }
  mock_resource "aws_ecs_task_definition" {
    defaults = { arn = "arn:aws:ecs:us-east-1:123456789012:task-definition/pedidos-api:1" }
  }
}

variables {
  # Os testes de módulo abaixo recebem os dois conjuntos de variáveis.
  nome                     = "pedidos-api"
  imagem_inicial           = "123456789012.dkr.ecr.us-east-1.amazonaws.com/pedidos-api:v1"
  vpc_id                   = "vpc-1"
  subnets_publicas         = ["subnet-1", "subnet-2"]
  subnets_privadas         = ["subnet-3", "subnet-4"]
  security_group_endpoints = "sg-endpoints"
  prefix_list_s3           = "pl-1"
}

run "privada_nao_tem_saida_para_internet" {
  module {
    source = "../modules/rede"
  }

  assert {
    condition     = length(aws_route_table.privada.route) == 0
    error_message = "A tabela de rotas privada não pode ter rota para a internet."
  }

  assert {
    condition     = length(distinct(aws_subnet.privada[*].availability_zone)) == 2
    error_message = "As subnets privadas precisam ficar em zonas diferentes."
  }
}

run "uma_zona_e_recusada" {
  command = plan
  module {
    source = "../modules/rede"
  }
  variables {
    quantidade_de_zonas = 1
  }
  expect_failures = [var.quantidade_de_zonas]
}

run "deploy_se_desfaz_sozinho" {
  module {
    source = "../modules/servico"
  }

  assert {
    condition     = aws_ecs_service.principal.deployment_circuit_breaker[0].rollback && aws_ecs_service.principal.alarms[0].rollback
    error_message = "Os dois mecanismos de rollback precisam estar ligados."
  }

  assert {
    condition     = length(aws_ecs_service.principal.alarms[0].alarm_names) == 2
    error_message = "O deploy precisa observar erros e latência."
  }

  assert {
    condition     = aws_ecs_service.principal.deployment_minimum_healthy_percent == 100
    error_message = "Um deploy não pode reduzir a capacidade."
  }
}

run "apply_nao_troca_a_versao" {
  module {
    source = "../modules/servico"
  }
  variables {
    imagem_inicial = "123456789012.dkr.ecr.us-east-1.amazonaws.com/pedidos-api:v2"
    tarefas        = { min = 3, max = 6 }
  }

  assert {
    condition     = aws_ecs_service.principal.desired_count == 2
    error_message = "A quantidade é do autoscaling: o apply não pode redefini-la."
  }

  assert {
    condition     = aws_appautoscaling_target.tarefas.min_capacity == 3
    error_message = "O novo mínimo precisa chegar ao autoscaling."
  }
}

run "sem_certificado_atende_em_http" {
  module {
    source = "../modules/servico"
  }

  assert {
    condition     = aws_lb_listener.http.default_action[0].type == "forward" && length(aws_lb_listener.https) == 0
    error_message = "Sem certificado só existe a porta 80."
  }
}

run "com_certificado_http_so_redireciona" {
  module {
    source = "../modules/servico"
  }
  variables {
    certificado_arn = "arn:aws:acm:us-east-1:123456789012:certificate/1"
  }

  assert {
    condition     = aws_lb_listener.http.default_action[0].type == "redirect" && length(aws_lb_listener.https) == 1
    error_message = "Com certificado, a porta 80 não pode servir conteúdo."
  }
}

run "minimo_de_uma_tarefa_e_recusado" {
  command = plan
  module {
    source = "../modules/servico"
  }
  variables {
    tarefas = { min = 1, max = 4 }
  }
  expect_failures = [aws_appautoscaling_target.tarefas]
}

run "imagem_fora_do_ecr_e_recusada" {
  command = plan
  variables {
    imagem_inicial = "nginx:latest"
  }
  expect_failures = [var.imagem_inicial]
}
