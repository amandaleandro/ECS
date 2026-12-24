# O que muda raramente e exige permissão alta: registro de imagens e identidade do
# pipeline. Fica fora da pilha do serviço para que um erro lá não alcance isto aqui.

data "aws_caller_identity" "atual" {}

locals {
  conta  = data.aws_caller_identity.atual.account_id
  github = "token.actions.githubusercontent.com"
}

resource "aws_ecr_repository" "imagens" {
  name                 = var.nome
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_lifecycle_policy" "imagens" {
  repository = aws_ecr_repository.imagens.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Manter as 30 mais recentes"
      selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 30 }
      action       = { type = "expire" }
    }]
  })
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://${local.github}"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "publicar" {
  name                 = "${var.nome}-publicar"
  max_session_duration = 3600

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        # Todas precisam valer ao mesmo tempo. O emissor é o mesmo para o GitHub inteiro.
        StringEquals = {
          "${local.github}:aud"           = "sts.amazonaws.com"
          "${local.github}:sub"           = "repo:${var.repositorio}:environment:${var.ambiente}"
          "${local.github}:repository_id" = var.repositorio_id
          "${local.github}:ref"           = "refs/heads/master"
        }
      }
    }]
  })
}

# Só o necessário para trocar a versão. Não cria, não apaga e não mexe em rede ou IAM.
resource "aws_iam_role_policy" "publicar" {
  name = "publicar"
  role = aws_iam_role.publicar.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "EntrarNoRegistro"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*" # a AWS não aceita restringir esta ação
      },
      {
        Sid    = "EnviarImagem"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeImages",
          "ecr:InitiateLayerUpload",
          "ecr:PutImage",
          "ecr:UploadLayerPart",
        ]
        Resource = aws_ecr_repository.imagens.arn
      },
      {
        Sid      = "LerDefinicao"
        Effect   = "Allow"
        Action   = "ecs:DescribeTaskDefinition"
        Resource = "*" # a AWS não aceita restringir esta ação
      },
      {
        Sid      = "RegistrarDefinicao"
        Effect   = "Allow"
        Action   = "ecs:RegisterTaskDefinition"
        Resource = "arn:aws:ecs:${var.regiao}:${local.conta}:task-definition/${var.nome}:*"
      },
      {
        Sid      = "TrocarVersao"
        Effect   = "Allow"
        Action   = ["ecs:DescribeServices", "ecs:UpdateService"]
        Resource = "arn:aws:ecs:${var.regiao}:${local.conta}:service/${var.nome}/${var.nome}"
      },
      {
        # Sem este limite, quem publica poderia rodar um container com qualquer role da conta.
        Sid    = "PassarSomenteAsRolesDoServico"
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = [
          "arn:aws:iam::${local.conta}:role/${var.nome}-execucao",
          "arn:aws:iam::${local.conta}:role/${var.nome}-tarefa",
        ]
        Condition = { StringEquals = { "iam:PassedToService" = "ecs-tasks.amazonaws.com" } }
      },
    ]
  })
}
