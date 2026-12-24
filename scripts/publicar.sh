#!/usr/bin/env bash
# Publica uma imagem no ECS e só termina com sucesso se ELA ficou no ar.
#
#   SERVICO=pedidos-api VERSAO=abc123 ./publicar.sh <imagem@sha256:...>
#
# "aws ecs wait services-stable" não serve aqui: depois de um rollback automático o
# serviço também fica estável, só que na versão antiga, e o pipeline terminaria verde.
set -euo pipefail

IMAGEM=${1:?informe a imagem}
: "${SERVICO:?}" "${VERSAO:?}"
INTERVALO=${INTERVALO:-10}
PRAZO=${PRAZO:-1200}

# Parte da última revisão da família, e não da que está no ar: assim as mudanças de CPU,
# memória ou variáveis feitas no Terraform entram junto com o próximo deploy.
definicao=$(aws ecs describe-task-definition --task-definition "$SERVICO" \
  --query taskDefinition --output json |
  jq --arg imagem "$IMAGEM" --arg versao "$VERSAO" '
    (.containerDefinitions[] | select(.name == "api")) |= (
      .image = $imagem
      | .environment = [(.environment // [])[] | select(.name != "VERSAO")]
                       + [{name: "VERSAO", value: $versao}]
    )
    | {family, taskRoleArn, executionRoleArn, networkMode, containerDefinitions, volumes,
       placementConstraints, requiresCompatibilities, cpu, memory, runtimePlatform,
       ephemeralStorage}
    | with_entries(select(.value != null))')

nova=$(aws ecs register-task-definition --cli-input-json "$definicao" \
  --query taskDefinition.taskDefinitionArn --output text)
echo "Revisão registrada: $nova"

aws ecs update-service --cluster "$SERVICO" --service "$SERVICO" \
  --task-definition "$nova" --query service.serviceName --output text >/dev/null

limite=$((SECONDS + PRAZO))
tolerancia=3 # consultas até a API do ECS refletir a troca; depois disso, é rollback
while ((SECONDS < limite)); do
  # shellcheck disable=SC2016 # as crases são da sintaxe do --query
  principal=$(aws ecs describe-services --cluster "$SERVICO" --services "$SERVICO" \
    --query 'services[0].deployments[?status==`PRIMARY`] | [0]' --output json)
  atual=$(jq -r .taskDefinition <<<"$principal")
  estado=$(jq -r .rolloutState <<<"$principal")

  if [[ $atual != "$nova" ]] && ((tolerancia-- > 0)); then
    sleep "$INTERVALO"
    continue
  fi
  if [[ $atual != "$nova" ]]; then
    echo "DESFEITO: o ECS voltou para $atual" >&2
    jq -r '.rolloutStateReason // empty' <<<"$principal" >&2
    exit 1
  fi
  tolerancia=0 # a nova versão já apareceu: se sumir, foi desfeita
  case $estado in
    COMPLETED) echo "No ar: $VERSAO"; exit 0 ;;
    FAILED) echo "FALHOU: $(jq -r .rolloutStateReason <<<"$principal")" >&2; exit 1 ;;
  esac
  echo "Aguardando ($estado, $(jq -r '"\(.runningCount)/\(.desiredCount)"' <<<"$principal") tarefas)"
  sleep "$INTERVALO"
done

echo "PRAZO ESGOTADO após ${PRAZO}s. O deploy segue em andamento no ECS." >&2
exit 1
