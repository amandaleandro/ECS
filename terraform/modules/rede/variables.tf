variable "nome" {
  type = string
}

variable "cidr" {
  description = "Faixa da VPC. Precisa ser /16: as subnets são /24."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.cidr, 0)) && endswith(var.cidr, "/16")
    error_message = "Informe um CIDR /16 válido."
  }
}

variable "quantidade_de_zonas" {
  type    = number
  default = 2

  validation {
    condition     = var.quantidade_de_zonas >= 2
    error_message = "O ALB exige pelo menos duas zonas, e uma só seria ponto único de falha."
  }
}
