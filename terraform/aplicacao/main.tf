module "rede" {
  source = "../modules/rede"

  nome = var.nome
}

module "servico" {
  source = "../modules/servico"

  nome                     = var.nome
  vpc_id                   = module.rede.vpc_id
  subnets_publicas         = module.rede.subnets_publicas
  subnets_privadas         = module.rede.subnets_privadas
  security_group_endpoints = module.rede.security_group_endpoints
  prefix_list_s3           = module.rede.prefix_list_s3
  imagem_inicial           = var.imagem_inicial
  certificado_arn          = var.certificado_arn
  protegido                = var.protegido

  # Sem as rotas e os endpoints, as primeiras tarefas não conseguem baixar a imagem.
  depends_on = [module.rede]
}
