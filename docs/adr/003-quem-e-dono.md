# ADR 003 · Quem é dono de quê

**Contexto.** Três sistemas escrevem no mesmo serviço do ECS: o Terraform, o pipeline e o autoscaling. Sem divisão, um `apply` de rotina desfaz o deploy de ontem ou derruba a escala no meio de um pico.

**Decisão.**

| Dono | O que controla |
|---|---|
| Terraform | Forma: rede, CPU, memória, alarmes, limites de escala |
| Pipeline | Versão: qual imagem está no ar |
| Autoscaling | Quantidade de tarefas |

O Terraform usa `ignore_changes` nos dois últimos. O pipeline monta a revisão nova a partir da **última registrada**, e não da que está no ar. Assim, uma mudança de memória feita no Terraform entra junto com o próximo deploy.

**O que se perde.**
- Mudar CPU ou memória não tem efeito imediato: exige um deploy.
- O `plan` não mostra qual versão está no ar.

**Duas pilhas.** Registro e identidade ficam em `fundacao`, e rede e serviço, em `aplicacao`. Mudam em ritmos diferentes, e um `destroy` do serviço não pode levar junto as imagens nem o acesso do pipeline.
