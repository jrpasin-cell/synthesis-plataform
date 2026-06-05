# Análise de Lacunas — Plataforma DRPS × Exigências da NR-1

> **Objetivo:** cruzar os requisitos do `banco-riscos-psicossociais.md` (exigências normativas
> NR-1/NR-17 + boas práticas) contra as features reais da plataforma `synthesis-plataform`
> (módulo DRPS), e identificar o que **já está coberto**, o que está **parcial** e o que é
> **lacuna**.
>
> **Base:** Manual GRO/PGR (MTE 2026) e Perguntas & Respostas (MTE 2026) + código do repositório
> (migrations 001–020, Spec.md, CLAUDE.md, painel.html). Análise sem alteração de código.
>
> Legenda: ✅ Coberto · ⚠️ Parcial / ponto de atenção · ❌ Lacuna · ⭐ Excede a exigência

---

## 1. Visão geral — o que a plataforma faz

Engine **determinística** (cálculo de escores, limiares, matriz, índices de confiabilidade) +
camada **adaptativa** (2 agentes de IA: Psicologia Organizacional e Gestão). Coleta anônima por
setor, avaliação qualitativa de probabilidade pela psicóloga, e geração de **4 relatórios**:
**Inventário**, **AEP**, **Critérios GRO (MSAR)** e **DRPS (resultados)**.

**Instrumento:** 13 tópicos / 50 questões (escala Likert 0–4) — **alinhados quase 1:1 com os
fatores oficiais do MTE**: T01 Assédio · T02 Falta de suporte · T03 Má gestão de mudanças ·
T04 Baixa clareza de papel · T05 Baixas recompensas · T06 Baixo controle/autonomia · T07 Baixa
justiça organizacional · T08 Eventos violentos/traumáticos · T09 Subcarga · T10 Sobrecarga ·
T11 Maus relacionamentos · T12 Difícil comunicação · T13 Trabalho remoto e isolado.

---

## 2. Estrutura documental do PGR — 3 documentos obrigatórios

| Documento obrigatório (NR-1) | Status | Onde está na plataforma |
|---|---|---|
| **Inventário de Riscos** (1.5.7.1 / 1.5.7.3) | ✅ | Relatório "Inventário" (`renderInventarioDoc`) |
| **Documento de Critérios do GRO** (1.5.4.4.2.2) | ✅ | Relatório "Critérios GRO — MSAR" (`renderAEPDoc`/MSAR) |
| **Plano de Ação** (1.5.5.2) | ❌ **LACUNA PRINCIPAL** | Tabela `planos_acao` existe, mas **sem documento exportável** completo. É "Fase 2 — aguardando Dra. Cláudia". |

> 🔴 **Lacuna crítica nº 1:** o **Plano de Ação** é um dos 3 documentos mínimos do PGR e ainda
> **não é um entregável pronto**. Hoje as ações da IA alimentam a coluna "medida proposta" do
> inventário, mas não existe um **Plano de Ação autônomo** com cronograma, responsável nominal,
> forma de acompanhamento e aferição de eficácia (itens do subitem 1.5.5.2.2).

---

## 3. Inventário de Riscos — itens obrigatórios (NR-1, 1.5.7.3.2)

| Item obrigatório | Status | Observação |
|---|---|---|
| a) Caracterização de processos e ambientes | ✅ | `caracterizacoes_setor.processos_ambientes` |
| b) Caracterização das atividades | ✅ | `caracterizacoes_setor.atividades` |
| c) Descrição dos perigos + **fontes geradoras** | ✅ | 13 tópicos + `avaliacoes_probabilidade.fontes_geradoras` |
| d) Possíveis lesões/agravos à saúde | ⚠️ | Existe (`AGRAVOS_SAUDE` por tópico, coluna no inventário), mas é **genérico/hardcoded por tópico**, não específico do contexto avaliado |
| e) Grupo de trabalhadores exposto + quantidade | ✅ | `setores.total_colaboradores`, respostas por setor/cargo |
| f) Medidas de prevenção existentes | ✅ | Controles implantados (`empresa_controles` + catálogo) |
| g) Caracterização da exposição (tempo/frequência/intensidade) | ⚠️ | Não há **campos estruturados**; é sintetizado como "Cenário de Exposição" no relatório (texto gerado). Funciona, mas não é dado auditável por campo |
| h) Dados da análise preliminar / AEP | ✅ | Relatório AEP + avaliações |
| i) Avaliação do risco + classificação | ✅ | Matriz Gravidade×Probabilidade + níveis |

---

## 4. Plano de Ação — itens obrigatórios (NR-1, 1.5.5.2.2)

| Item | Status | Observação |
|---|---|---|
| Medidas (introduzir/aprimorar/manter) | ⚠️ | IA sugere ações (psicológica + organizacional), mas sem documento estruturado |
| Cronograma (prazos) | ⚠️ | `planos_acao.prazo` existe no banco; **sem UI/relatório** |
| Responsáveis | ⚠️ | `planos_acao.responsavel_id` existe; **sem fluxo** |
| Forma de acompanhamento | ❌ | Não implementado |
| Aferição de eficácia | ❌ | Não implementado |
| Prioridade por nº de trabalhadores expostos | ✅ | Previsto nos critérios MSAR (priorização) |

> 🔴 **Consolida a lacuna nº 1.** A infraestrutura de dados existe (`planos_acao`), falta a
> **camada de produto**: gerar/gerir o Plano de Ação e exportá-lo como documento NR-1.

---

## 5. Conceitos e metodologia (NR-1 / MSAR)

| Requisito | Status | Observação |
|---|---|---|
| Perigo ≠ Risco | ✅ | Definido no documento MSAR |
| **Severidade = magnitude da PIOR consequência** (1.5.4.4.4.1) | ⚠️ **Divergência conceitual** | A plataforma usa **"Severidade = nível do escore Likert do tópico"** (média 0–4). A NR-1 define severidade pela **magnitude da pior lesão/agravo possível**, não pela percepção média. Defensável para psicossocial (difícil metrificar), mas **pode ser questionado por fiscal técnico**. Recomenda-se **documentar a justificativa metodológica** no MSAR |
| Probabilidade = exigências da atividade + eficácia das medidas (1.5.4.4.5.3) | ✅ | Avaliação qualitativa humana (3 níveis) + controles existentes |
| Matriz Severidade × Probabilidade → níveis | ✅ | Inclui nível Crítico |
| **Avaliação do AMBIENTE, nunca do indivíduo** | ✅ ⭐ | Regra absoluta no CLAUDE.md; unidade = setor; zero termo clínico individual |
| Não confundir com exame psicossocial individual | ✅ | Confirmado pelo desenho setorial |
| Trabalho real × prescrito | ✅ | Caracterização + análise da IA |
| Ferramenta não precisa ser validada (mas é boa conduta) | ⚠️ | Instrumento **próprio** (não validado cientificamente). **Não é obrigatório**, mas validação futura agrega segurança |

---

## 6. AEP / AET (NR-17)

| Requisito | Status | Observação |
|---|---|---|
| AEP (sempre obrigatória) | ✅ | Relatório AEP gerado |
| AET (condicional, item 17.3.2) | ❌ | Não há AET nem **sinalização automática** de quando ela é exigida (avaliação aprofundada, insuficiência de ações, indicação do PCMSO, decorrente de acidente/doença) |

---

## 7. Acompanhamento, revisão e ciclo de vida

| Requisito | Status | Observação |
|---|---|---|
| Acompanhamento/aferição das medidas (1.5.5.3.2) | ❌ | Sem módulo de monitoramento da execução |
| **Reavaliação a cada 2 anos** (ou 6 situações — 1.5.4.4.6) | ❌ | Sem controle de ciclo / alerta de revisão |
| Histórico do inventário por **20 anos** (1.5.7.3.3.1) | ⚠️ | Dados preservados (governança de análises), mas **sem política formal de retenção** |
| Comunicação dos riscos/medidas aos trabalhadores (6.3 Manual) | ❌ | Sem módulo de devolutiva/comunicação aos trabalhadores |

---

## 8. Boas práticas e rastreabilidade

| Item | Status | Observação |
|---|---|---|
| Sigilo / anonimato da coleta | ✅ | Formulário anon, `ip_hash`, sem identificação individual |
| **Rastreabilidade / auditabilidade** | ✅ ⭐ | Governança de análises, versionamento de prompts, histórico imutável, separação cálculo×IA |
| **Índices de confiabilidade estatística (DAQ/IDT/ICR)** | ✅ ⭐ | Rigor além do exigido |
| **Indicadores de Saúde Ocupacional / eSocial (S-2210/2220/2240)** | ✅ ⭐ | Integra afastamentos, CAT, PCMSO, atestados — **forte diferencial**, conecta nexo causal |
| Participação dos trabalhadores | ⚠️ | Coberta na **coleta** (questionário). A NR-1 pede participação também na identificação, mudanças e acompanhamento — hoje fora do sistema |
| **Amostragem estatística mínima (95% confiança)** | ❌ | Boa prática do banco **não implementada**; coleta vai até `total_colaboradores`, sem cálculo de amostra mínima representativa |

---

## 9. Abrangência / casos especiais

| Caso | Status | Observação |
|---|---|---|
| Trabalho remoto/híbrido | ✅ | T13 é um tópico do instrumento; setores podem ser remotos |
| MEI/ME/EPP dispensados de PGR (AEP obrigatória) | ⚠️ | Sistema é orientado a PGR; não há fluxo "AEP isolada" para dispensados (nicho) |
| Gestão de terceiros / contratadas (NR-18 construção) | ❌ | Sem integração de inventário de contratada ao da contratante |

---

## 10. Síntese — prioridização das lacunas

### 🔴 Críticas (exigência normativa, alta prioridade)
1. **Plano de Ação completo e exportável** — documento NR-1 obrigatório (cronograma, responsável,
   acompanhamento, aferição). É a maior lacuna. (Seções 2 e 4)
2. **Acompanhamento da execução + aferição de eficácia das medidas** (1.5.5.3.2). (Seção 7)
3. **Controle de reavaliação periódica (2 anos / 6 situações)** com alerta. (Seção 7)
4. **Severidade — alinhar/documentar a metodologia** vs "pior consequência" da NR-1. (Seção 5)

### 🟡 Importantes (atenção / boas práticas)
5. Caracterização da exposição em **campos estruturados** (tempo/frequência/intensidade). (Seção 3g)
6. Possíveis agravos **específicos do contexto**, não só hardcoded por tópico. (Seção 3d)
7. **Amostragem estatística mínima (95%)** no planejamento da coleta. (Seção 8)
8. **Sinalização automática de quando a AET é necessária**. (Seção 6)
9. **Comunicação/devolutiva aos trabalhadores** dos riscos e medidas. (Seção 7)

### 🟢 Desejáveis (futuro / nicho)
10. Validação científica do instrumento DRPS.
11. Fluxo "AEP isolada" para MEI/ME/EPP dispensados de PGR.
12. Gestão de terceiros (NR-18).
13. Política formal de retenção de 20 anos.

### ⭐ Pontos fortes (a plataforma EXCEDE a exigência)
- Foco no setor/ambiente, nunca no indivíduo (alinhamento absoluto com a NR-1).
- 13 tópicos alinhados aos fatores oficiais do MTE.
- Indicadores de Saúde Ocupacional integrados ao eSocial (nexo causal).
- Índices de confiabilidade estatística (DAQ/IDT/ICR).
- Rastreabilidade/governança da IA e separação cálculo×interpretação.
- 3º documento obrigatório (Critérios GRO/MSAR) já implementado — muitos concorrentes esquecem.

---

## 11. Conclusão

A plataforma **cobre a maior parte das exigências da NR-1** e em vários pontos **excede** as boas
práticas. **Não cobre integralmente** o ciclo completo do GRO: a principal lacuna é o **Plano de
Ação** (documento obrigatório) e todo o **pós-diagnóstico** (acompanhamento, aferição de eficácia
e reavaliação periódica). Há ainda um **ponto metodológico** a resolver/documentar (conceito de
severidade) e algumas boas práticas a incorporar (amostragem, caracterização estruturada da
exposição, sinalização de AET, comunicação aos trabalhadores).

**Em uma frase:** a ferramenta faz muito bem o **diagnóstico** (identificação + avaliação +
inventário + critérios + AEP); falta fechar o **ciclo de gestão** (plano de ação → execução →
acompanhamento → reavaliação), que é o que transforma o GRO em "documento vivo" exigido pela NR-1.
