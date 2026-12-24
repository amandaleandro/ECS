# Provider simulado: roda sem conta na AWS.
mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" }
  }
  mock_resource "aws_ecr_repository" {
    defaults = { arn = "arn:aws:ecr:us-east-1:123456789012:repository/pedidos-api" }
  }
}

run "confianca_restrita" {
  assert {
    condition = jsondecode(aws_iam_role.publicar.assume_role_policy).Statement[0].Condition.StringEquals == {
      "token.actions.githubusercontent.com:aud"           = "sts.amazonaws.com"
      "token.actions.githubusercontent.com:sub"           = "repo:amandaleandro/ECS:environment:producao"
      "token.actions.githubusercontent.com:repository_id" = "936068691"
      "token.actions.githubusercontent.com:ref"           = "refs/heads/master"
    }
    error_message = "A role só pode ser assumida por este repositório, pela master e pelo ambiente protegido."
  }
}

run "permissoes_minimas" {
  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.publicar.policy).Statement :
      s.Resource != "*" || contains(["EntrarNoRegistro", "LerDefinicao"], s.Sid)
    ])
    error_message = "Só as duas ações que a AWS não permite restringir podem usar Resource = *."
  }

  assert {
    condition = alltrue([
      for acao in flatten([for s in jsondecode(aws_iam_role_policy.publicar.policy).Statement : s.Action]) :
      !strcontains(acao, "*")
    ])
    error_message = "Nenhuma ação pode usar curinga."
  }
}

run "repositorio_id_precisa_ser_numerico" {
  command = plan
  variables {
    repositorio_id = "amandaleandro/ECS"
  }
  expect_failures = [var.repositorio_id]
}
