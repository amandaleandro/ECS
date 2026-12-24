# ADR 001 · Fargate no lugar de instâncias EC2

**Contexto.** A primeira versão deste projeto pedia ao ECS para usar instâncias EC2, mas nenhuma era criada: o serviço nunca conseguiria iniciar uma tarefa. Era preciso escolher entre criar as instâncias ou dispensá-las.

**Decisão.** Fargate. O mínimo de tarefas roda em capacidade garantida, e só o excedente do autoscaling vai para Fargate Spot.

**Por quê.** Com instâncias, o time passa a cuidar de AMI, correções do sistema, drenagem e autoscaling em dois níveis. Para um serviço pequeno, esse trabalho custa mais do que a diferença de preço.

**O que se perde.**
- Preço por vCPU maior do que o de uma instância bem ocupada.
- Sem DaemonSet, GPU ou acesso ao host. Agentes precisam ser sidecars.
- Tarefas Spot podem ser retiradas com 2 min de aviso. A aplicação drena em 25 s.

**Quando rever.** Quando a carga for grande e constante a ponto de manter instâncias acima de cerca de 70% de uso, ou quando for preciso GPU.
