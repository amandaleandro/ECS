# ECS na AWS: deploy que se desfaz sozinho

API em ECS Fargate, com Terraform e GitHub Actions, sem nenhuma chave da AWS guardada. O projeto responde a uma pergunta: **o que acontece quando a versão nova está quebrada?**

```mermaid
flowchart LR
  internet((Internet)) --> alb[ALB<br/>subnets públicas]
  subgraph privada[Subnets privadas, sem rota para a internet]
    t1[Tarefa<br/>zona A]
    t2[Tarefa<br/>zona B]
    ep[Endpoints da VPC]
  end
  alb --> t1 & t2
  t1 & t2 --> ep --> aws[ECR, S3 e CloudWatch Logs]
  gh[GitHub Actions] -- OIDC --> role[Role só de publicação] --> ecs[Serviço no ECS]
```

## Dois jeitos de um deploy falhar

| Falha | Quem percebe | Simular (variável da tarefa) |
|---|---|---|
| A versão não sobe | Circuit breaker do ECS | `FALHA=nao-inicia` |
| Sobe saudável, mas responde erro ao cliente | Alarmes de 5xx e p99 no ALB | `FALHA=erro-500` |

A segunda é a perigosa: `/healthz` responde 200, e só com o circuit breaker o deploy seria dado como bom. Nos dois casos, o ECS volta para a versão anterior.

## O pipeline verde que mentia

Depois de um rollback automático, o serviço está **estável**, só que na versão antiga. `aws ecs wait services-stable` termina com sucesso, o pipeline fica verde e ninguém percebe que o deploy não aconteceu. O problema é [conhecido na action oficial](https://github.com/aws-actions/amazon-ecs-deploy-task-definition/issues/494).

O [publicar.sh](scripts/publicar.sh) só termina com sucesso se a revisão **que ele registrou** ficou no ar. Os [testes](scripts/publicar_teste.sh) cobrem rollback em andamento, rollback já estável, atraso da API e prazo esgotado.

## Decisões

- [ADR 001 · Fargate no lugar de instâncias EC2](docs/adr/001-fargate.md)
- [ADR 002 · Rede sem saída para a internet, e quanto isso custa](docs/adr/002-rede-sem-internet.md)
- [ADR 003 · Quem é dono de quê: Terraform, pipeline e autoscaling](docs/adr/003-quem-e-dono.md)
- [ADR 004 · Rolling com alarmes no lugar de blue/green](docs/adr/004-rolling-com-alarmes.md)

## Custo

Cerca de **US$ 86 por mês** em us-east-1, com 2 tarefas e pouco tráfego:

| Item | Conta (730 h) | US$/mês |
|---|---|---|
| Endpoints da VPC | 3 × 2 zonas × 0,01 | 43,80 |
| Fargate, 0,25 vCPU e 0,5 GB | 2 × 0,0123 | 18,02 |
| ALB, sem tráfego | 0,0225 | 16,43 |
| IPv4 público do ALB | 2 × 0,005 | 7,30 |

Preços de 2026, sem impostos, logs, métricas e tráfego. Confirme na calculadora da AWS antes de subir e destrua ao terminar: a rede custa mais do que a aplicação.

## Testar sem conta na AWS

```bash
./scripts/publicar_teste.sh

for p in fundacao aplicacao; do
  terraform -chdir=terraform/$p init -backend=false && terraform -chdir=terraform/$p test
done

pip install 'moto[server,all]' awscli && ./scripts/simular.sh
```

O `simular.sh` cria, publica, reaplica e destrói tudo em uma AWS simulada. Ele prova a ordem de criação e que o Terraform não desfaz um deploy. **Não prova** rollback, autoscaling nem rede: o simulador não executa containers.

## Subir na AWS

```bash
# 1. Bucket do state, uma vez
./scripts/criar-bucket-de-state.sh NOME-UNICO-DO-BUCKET

# 2. Registro de imagens e identidade do pipeline
terraform -chdir=terraform/fundacao init -backend-config=../state.s3.tfbackend
terraform -chdir=terraform/fundacao apply

# 3. Primeira imagem: o serviço não alcança registros públicos
REGISTRO=$(terraform -chdir=terraform/fundacao output -raw registro)
aws ecr get-login-password | docker login --username AWS --password-stdin "${REGISTRO%%/*}"
docker build --platform linux/amd64 -t "$REGISTRO:inicial" app && docker push "$REGISTRO:inicial"

# 4. Rede e serviço
terraform -chdir=terraform/aplicacao init -backend-config=../state.s3.tfbackend
terraform -chdir=terraform/aplicacao apply -var "imagem_inicial=$REGISTRO:inicial"
```

Depois, no GitHub:

1. Crie o ambiente `producao`, com revisor e restrito à branch `master`.
2. Crie as variáveis `REGISTRO` e `ROLE_PUBLICAR` com os outputs da `fundacao`. Não são segredos. Sem elas, o job de publicação é ignorado.

Se a conta já tiver um provedor OIDC do GitHub, importe-o antes do passo 2, porque a AWS só aceita um por conta. Depois do primeiro `init`, versione os `.terraform.lock.hcl`.

Para destruir: `terraform -chdir=terraform/aplicacao apply -var protegido=false -var "imagem_inicial=$REGISTRO:inicial"` e depois `destroy` com as mesmas variáveis.

## O que ficou de fora

- **Flow logs da VPC**: em produção eu ligaria. Aqui dobrariam o esforço de leitura do código sem mudar a pergunta do projeto.
- **HTTPS**: basta informar `certificado_arn`. Sem domínio próprio não há certificado válido, então o laboratório usa HTTP.
- **WAF e logs de acesso do ALB**: dependem de quem é o público do serviço.
