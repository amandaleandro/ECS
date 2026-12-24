#!/usr/bin/env bash
# Testa publicar.sh com uma "aws" falsa que devolve uma sequência de respostas.
set -euo pipefail
cd "$(dirname "$0")"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/aws" <<'AWS'
#!/usr/bin/env bash
case "$2" in
  describe-task-definition) cat "$DIR/definicao.json" ;;
  register-task-definition) printf '%s' "$4" >"$DIR/registrada.json"; echo "td:8" ;;
  update-service) echo ok ;;
  describe-services)
    n=$(cat "$DIR/n" 2>/dev/null || echo 1)
    echo $((n + 1)) >"$DIR/n"
    # Depois da última resposta, repete-a.
    sed -n "${n}p" "$DIR/respostas" | grep . || tail -1 "$DIR/respostas" ;;
esac
AWS
chmod +x "$tmp/aws"

cat >"$tmp/definicao.json" <<'J'
{"family":"api","cpu":"256","memory":"512","revision":7,"status":"ACTIVE","taskRoleArn":null,
 "taskDefinitionArn":"td:7","registeredBy":"alguem","containerDefinitions":[
  {"name":"api","image":"antiga","environment":[{"name":"VERSAO","value":"v0"},{"name":"OUTRA","value":"x"}]},
  {"name":"sidecar","image":"intocada"}]}
J

r() { printf '{"taskDefinition":"%s","rolloutState":"%s","rolloutStateReason":"motivo","runningCount":1,"desiredCount":2}\n' "$1" "$2"; }

falhas=0
caso() { # nome, código esperado, texto esperado; respostas pela entrada padrão
  cat >"$tmp/respostas"
  rm -f "$tmp/n"
  local saida codigo=0
  saida=$(DIR=$tmp PATH="$tmp:$PATH" SERVICO=api VERSAO=v1 INTERVALO=${4:-0} PRAZO=${5:-5} \
    ./publicar.sh nova@sha256:abc 2>&1) || codigo=$?
  if [[ $codigo -eq $2 && $saida == *"$3"* ]]; then
    echo "ok    $1"
  else
    echo "FALHA $1 (código $codigo): $saida"
    falhas=$((falhas + 1))
  fi
}

{ r td:8 IN_PROGRESS; r td:8 COMPLETED; } >"$tmp/e"; caso "deploy concluído" 0 "No ar: v1" <"$tmp/e"
{ r td:8 IN_PROGRESS; r td:7 IN_PROGRESS; } >"$tmp/e"; caso "rollback em andamento é falha" 1 "DESFEITO" <"$tmp/e"
{ r td:7 COMPLETED; } >"$tmp/e"; caso "rollback já estável é falha" 1 "voltou para td:7" <"$tmp/e"
{ r td:7 COMPLETED; r td:8 IN_PROGRESS; r td:8 COMPLETED; } >"$tmp/e"; caso "atraso da API não é rollback" 0 "No ar: v1" <"$tmp/e"
{ r td:8 FAILED; } >"$tmp/e"; caso "falha sem rollback" 1 "FALHOU: motivo" <"$tmp/e"
{ r td:8 IN_PROGRESS; } >"$tmp/e"; caso "prazo esgotado" 1 "PRAZO ESGOTADO" 1 2 <"$tmp/e"

if jq -e '
  .containerDefinitions[0].image == "nova@sha256:abc"
  and .containerDefinitions[0].environment == [{name:"OUTRA",value:"x"},{name:"VERSAO",value:"v1"}]
  and .containerDefinitions[1].image == "intocada"
  and (has("revision") or has("status") or has("taskDefinitionArn") or has("registeredBy") or has("taskRoleArn") | not)
' "$tmp/registrada.json" >/dev/null; then
  echo "ok    definição registrada troca só imagem e versão"
else
  echo "FALHA definição registrada: $(cat "$tmp/registrada.json")"
  falhas=$((falhas + 1))
fi

exit "$((falhas > 0))"
