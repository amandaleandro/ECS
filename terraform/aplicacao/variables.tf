variable "nome" {
  description = "Nome do serviço. Precisa ser igual ao da pilha fundacao."
  type        = string
  default     = "pedidos-api"
}

variable "regiao" {
  type    = string
  default = "us-east-1"
}

variable "imagem_inicial" {
  description = "Imagem no ECR usada na criação. As subnets privadas não alcançam registros públicos."
  type        = string

  validation {
    condition     = can(regex("\\.dkr\\.ecr\\.", var.imagem_inicial))
    error_message = "A imagem precisa estar no ECR: não há rota de internet para baixar de outro lugar."
  }
}

variable "certificado_arn" {
  type    = string
  default = null
}

variable "protegido" {
  type    = bool
  default = true
}
