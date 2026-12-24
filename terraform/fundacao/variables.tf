variable "nome" {
  description = "Nome do serviço. Precisa ser igual ao da pilha aplicacao."
  type        = string
  default     = "pedidos-api"
}

variable "regiao" {
  type    = string
  default = "us-east-1"
}

variable "repositorio" {
  description = "dono/nome no GitHub."
  type        = string
  default     = "amandaleandro/ECS"
}

variable "repositorio_id" {
  description = "ID numérico: gh api repos/DONO/NOME --jq .id"
  type        = string
  default     = "936068691"

  validation {
    condition     = can(regex("^[0-9]+$", var.repositorio_id))
    error_message = "Use o ID numérico: nomes podem ser reaproveitados por outra conta."
  }
}

variable "ambiente" {
  description = "Ambiente do GitHub autorizado a publicar."
  type        = string
  default     = "producao"
}
