data "aws_region" "atual" {}

data "aws_availability_zones" "disponiveis" {
  state = "available"
}

locals {
  zonas = slice(data.aws_availability_zones.disponiveis.names, 0, var.quantidade_de_zonas)
}

resource "aws_vpc" "principal" {
  cidr_block           = var.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true # exigido pelo DNS privado dos endpoints

  tags = { Name = var.nome }
}

# O security group padrão libera tudo entre seus membros. Declarado vazio, ele fica sem
# nenhuma regra, e um recurso criado sem security group não ganha acesso por acidente.
resource "aws_default_security_group" "vazio" {
  vpc_id = aws_vpc.principal.id
}

# --- Pública: só o balanceador mora aqui ---

resource "aws_internet_gateway" "principal" {
  vpc_id = aws_vpc.principal.id

  tags = { Name = var.nome }
}

resource "aws_subnet" "publica" {
  count = var.quantidade_de_zonas

  vpc_id            = aws_vpc.principal.id
  availability_zone = local.zonas[count.index]
  cidr_block        = cidrsubnet(var.cidr, 8, count.index)

  tags = { Name = "${var.nome}-publica-${local.zonas[count.index]}" }
}

resource "aws_route_table" "publica" {
  vpc_id = aws_vpc.principal.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.principal.id
  }

  tags = { Name = "${var.nome}-publica" }
}

resource "aws_route_table_association" "publica" {
  count = var.quantidade_de_zonas

  subnet_id      = aws_subnet.publica[count.index].id
  route_table_id = aws_route_table.publica.id
}

# --- Privada: as tarefas. Não existe rota para a internet, nem de saída (ADR 002) ---

resource "aws_subnet" "privada" {
  count = var.quantidade_de_zonas

  vpc_id            = aws_vpc.principal.id
  availability_zone = local.zonas[count.index]
  cidr_block        = cidrsubnet(var.cidr, 8, count.index + 100)

  tags = { Name = "${var.nome}-privada-${local.zonas[count.index]}" }
}

resource "aws_route_table" "privada" {
  vpc_id = aws_vpc.principal.id

  tags = { Name = "${var.nome}-privada" }
}

resource "aws_route_table_association" "privada" {
  count = var.quantidade_de_zonas

  subnet_id      = aws_subnet.privada[count.index].id
  route_table_id = aws_route_table.privada.id
}

# --- Endpoints: o mínimo para o Fargate baixar a imagem e gravar log ---

resource "aws_security_group" "endpoints" {
  name        = "${var.nome}-endpoints"
  description = "HTTPS da VPC para os servicos da AWS"
  vpc_id      = aws_vpc.principal.id
}

resource "aws_vpc_security_group_ingress_rule" "endpoints" {
  security_group_id = aws_security_group.endpoints.id
  description       = "HTTPS de dentro da VPC"
  cidr_ipv4         = var.cidr
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_endpoint" "interface" {
  for_each = toset(["ecr.api", "ecr.dkr", "logs"])

  vpc_id              = aws_vpc.principal.id
  service_name        = "com.amazonaws.${data.aws_region.atual.region}.${each.value}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = aws_subnet.privada[*].id
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true

  tags = { Name = "${var.nome}-${each.value}" }
}

# As camadas das imagens ficam no S3. O endpoint do tipo Gateway é gratuito.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.principal.id
  service_name      = "com.amazonaws.${data.aws_region.atual.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.privada.id]

  tags = { Name = "${var.nome}-s3" }
}
