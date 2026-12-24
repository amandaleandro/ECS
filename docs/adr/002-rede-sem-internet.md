# ADR 002 · Rede sem saída para a internet, e quanto isso custa

**Contexto.** As tarefas precisam baixar a imagem e gravar logs. Elas não chamam nenhum serviço externo.

**Opções**, em us-east-1, duas zonas, 730 h por mês e preços de 2026:

| Opção | US$/mês fixo | Saída para a internet | Se uma zona cair |
|---|---|---|---|
| Tarefas em subnet pública | 7,30 | livre | continua |
| Um NAT gateway | 36,50 | livre | pode parar tudo |
| **Endpoints da VPC** | **43,80** | **nenhuma** | continua |
| Um NAT por zona | 73,00 | livre | continua |

Cada NAT foi contado com o seu IPv4 público, e as tarefas em subnet pública, com um IPv4 cada.

**Decisão.** Endpoints. Por US$ 7 a mais do que o NAT único, uma aplicação invadida não tem para onde enviar dados nem de onde baixar ferramentas, e não há ponto único de falha.

**O que se perde.**
- Qualquer integração externa (pagamento, e-mail) exige rever esta decisão.
- Imagens só do ECR. Por isso o Terraform recusa imagens de outros registros.
- O custo cresce a cada serviço da AWS usado: um endpoint novo custa 14,60 em duas zonas. A partir de cinco endpoints (73,00), a conta empata com um NAT por zona, e resta só o argumento de segurança.

**Limite do controle.** Os endpoints aceitam qualquer bucket ou registro da AWS. Fechar também esse caminho exige políticas nos endpoints.
