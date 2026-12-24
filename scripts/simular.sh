#!/usr/bin/env bash
# Aplica as duas pilhas em uma AWS simulada (moto), publica uma versão e destrói tudo.
# Não precisa de conta. Requer: pip install 'moto[server,all]' awscli, jq e terraform.
set -euo pipefail
cd "$(dirname "$0")/.."

TF=${TF:-terraform}
export AWS_ENDPOINT_URL=http://127.0.0.1:5555 AWS_DEFAULT_REGION=us-east-1
export AWS_ACCESS_KEY_ID=simulada AWS_SECRET_ACCESS_KEY=simulada AWS_PAGER=
unset AWS_PROFILE AWS_SESSION_TOKEN

tmp=$(mktemp -d)
MOTO_IAM_LOAD_MANAGED_POLICIES=true moto_server -p 5555 >"$tmp/moto.log" 2>&1 &
moto=$!
trap 'kill $moto; wait $moto 2>/dev/null || true; rm -rf "$tmp"' EXIT
for _ in {1..50}; do curl -sf "$AWS_ENDPOINT_URL/moto-api/" >/dev/null && break; sleep 0.2; done

# Trabalha em uma cópia, com state local: o backend real nunca é tocado.
cp -R terraform "$tmp/"
# O moto não implementa as tags do Application Auto Scaling, e o provider ficaria tentando
# para sempre. Esta parte é coberta só pelos testes em terraform/tests.
rm "$tmp/terraform/modules/servico/escala.tf"
for pilha in fundacao aplicacao; do
  printf 'terraform {\n  backend "local" {}\n}\n' >"$tmp/terraform/$pilha/backend_override.tf"
  (cd "$tmp/terraform/$pilha" && $TF init -input=false -no-color >/dev/null)
done
tf() { local pilha=$1; shift; (cd "$tmp/terraform/$pilha" && $TF "$@" -input=false -no-color); }
passo() { printf '\n== %s\n' "$1"; }

passo "Cria a fundação e o serviço"
tf fundacao apply -auto-approve | tail -4
registro=$(cd "$tmp/terraform/fundacao" && $TF output -raw registro)
export TF_VAR_imagem_inicial="$registro:inicial" TF_VAR_protegido=false
tf aplicacao apply -auto-approve | grep 'Apply complete'

passo "O pipeline troca a versão"
# O moto registra a troca, mas nunca conclui um deploy: aqui o script sempre termina em erro.
# Sucesso, falha e rollback são testados em publicar_teste.sh.
SERVICO=pedidos-api VERSAO=v2 INTERVALO=1 PRAZO=1 \
  ./scripts/publicar.sh "$registro@sha256:$(printf v2 | sha256sum | cut -d' ' -f1)" 2>/dev/null || true
no_ar() {
  aws ecs describe-services --cluster pedidos-api --services pedidos-api \
    --query 'services[0].taskDefinition' --output text
}
[[ $(no_ar) == *:2 ]]

passo "Um novo apply não desfaz a versão publicada"
tf aplicacao apply -auto-approve | grep 'Apply complete'
echo "Continua no ar: $(no_ar)"
[[ $(no_ar) == *:2 ]]

passo "Destrói tudo"
tf aplicacao destroy -auto-approve | grep 'Destroy complete'
