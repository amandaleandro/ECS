variable "nome" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnets_publicas" {
  type = list(string)
}

variable "subnets_privadas" {
  type = list(string)
}

variable "security_group_endpoints" {
  type = string
}

variable "prefix_list_s3" {
  type = string
}

variable "imagem_inicial" {
  description = "Usada só na criação. Depois, quem troca a versão é o pipeline."
  type        = string
}

variable "cpu" {
  type    = number
  default = 256
}

variable "memoria" {
  type    = number
  default = 512
}

variable "tarefas" {
  type = object({
    min = number
    max = number
  })
  default = { min = 2, max = 6 }
}

variable "requisicoes_por_minuto_por_tarefa" {
  description = "Alvo do autoscaling. Ponto de partida: meça com teste de carga e ajuste."
  type        = number
  default     = 3000
}

variable "latencia_p99_segundos" {
  type    = number
  default = 0.5
}

variable "certificado_arn" {
  description = "Certificado do ACM. Sem ele, o serviço atende só em HTTP."
  type        = string
  default     = null
}

variable "protegido" {
  description = "Impede apagar o balanceador."
  type        = bool
  default     = true
}
