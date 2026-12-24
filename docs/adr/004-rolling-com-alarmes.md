# ADR 004 · Rolling com alarmes no lugar de blue/green

**Contexto.** O ECS também oferece blue/green, canário e linear nativos. Todos permitem desfazer.

**Decisão.** Rolling, com circuit breaker e dois alarmes do ALB.

**Por quê.** Para um serviço sem estado e com deploy de poucos minutos, o rolling já entrega o principal: capacidade nunca abaixo de 100% e rollback automático. São menos recursos para manter.

**O que se perde.**
- Durante o deploy as duas versões atendem juntas, então mudanças de contrato precisam ser compatíveis com a anterior.
- Com duas tarefas, metade dos clientes pode ver o erro até o alarme disparar: são dois períodos de 1 min, mais o atraso da métrica. No blue/green com tráfego de teste, ninguém veria.
- O alarme mede as duas versões misturadas. Um erro que atinge 3% das requisições da versão nova aparece como 1,5% e não chega ao limite de 2%.

**Quando rever.** Quando um deploy ruim por 2 a 3 min custar mais do que manter dois ambientes. O projeto [sre-devops-labs](https://github.com/amandaleandro/sre-devops-labs) mostra a alternativa com canário e análise por versão no Kubernetes.
