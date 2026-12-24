#!/usr/bin/env bash
# Cria o bucket do state. Roda uma vez, antes de tudo: o Terraform não pode guardar o
# próprio state em um bucket que ele ainda vai criar.
#
#   ./criar-bucket-de-state.sh nome-unico-do-bucket [regiao]
set -euo pipefail

BUCKET=${1:?informe o nome do bucket}
REGIAO=${2:-us-east-1}
s3() { aws s3api "$@" --region "$REGIAO" --bucket "$BUCKET"; }

if ! s3 head-bucket >/dev/null 2>&1; then
  # us-east-1 é a única região em que LocationConstraint é proibido.
  if [[ $REGIAO == us-east-1 ]]; then
    s3 create-bucket >/dev/null
  else
    s3 create-bucket --create-bucket-configuration "LocationConstraint=$REGIAO" >/dev/null
  fi
fi

# O versionamento é o que permite recuperar um state corrompido.
s3 put-bucket-versioning --versioning-configuration Status=Enabled
s3 put-public-access-block --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

destino="$(dirname "$0")/../terraform/state.s3.tfbackend"
printf 'bucket = "%s"\nregion = "%s"\n' "$BUCKET" "$REGIAO" >"$destino"
echo "Pronto. Configuração salva em terraform/state.s3.tfbackend"
