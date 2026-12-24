terraform {
  required_version = ">= 1.10"

  # Bucket e região: terraform init -backend-config=../state.s3.tfbackend
  backend "s3" {
    key          = "aplicacao.tfstate"
    encrypt      = true
    use_lockfile = true # trava no próprio S3, sem tabela no DynamoDB
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.regiao

  default_tags {
    tags = {
      projeto     = var.nome
      gerenciado  = "terraform"
      repositorio = "amandaleandro/ECS"
    }
  }
}
