# Governança de Memória e Aprendizado Supervisionado dos Agentes

**Documento:** `docs/architecture/learning-governance.md`
**Criado em:** 2026-05-18
**Estado documentado em:** 2026-05-19 (Fase A + B concluídas)
**Escopo:** Agente de Psicologia Organizacional + Agente de Gestão Organizacional
**Referências:** `Spec.md` (Fase 1 concluída), `supabase/functions/agente-psicossocial/index.ts`, `migrations/`

---

## Objetivo

Definir como os agentes de IA podem evoluir com validações e correções humanas sem gerar aprendizado caótico, perda de rastreabilidade ou deriva interpretativa.

O aprendizado supervisionado nesta plataforma **não é automático**. Cada sinal de aprendizado passa por validação humana deliberada antes de influenciar futuras análises.

---

## 1. Estado Atual — 2026-05-19

### 1.1 O que está implementado

**Edge Function:** `supabase/functions/agente-psicossocial/index.ts`
- Dois agentes em uma função: Psicologia Organizacional + Gestão Organizacional
- Modelo: `claude-sonnet-4-5` | `max_tokens: 16000` | beta `output-128k-2025-02-19`
- Comunicação: streaming SSE (`text/event-stream`)
- Modos: `psicologia` | `gestao` | `ambos`
- Deploy: Supabase Pro (`fmlsvuxvicqvqyeedoth`), wall-clock 400s, versão 16
- `VERSAO_PROMPT = 'v1.1'` — prompts com filtro Médio/Alto/Crítico e limites de concisão

**Tabela `drps.analises_agente`** — schema real confirmado em produção (migrations 018 + 020):

| Campo | Tipo | Descrição | Origem |
|---|---|---|---|
| `id` | UUID PK | `gen_random_uuid()` | original |
| `aplicacao_id` | UUID | FK `drps.aplicacoes` ON DELETE CASCADE | original |
| `setor_id` | UUID | FK `drps.setores` ON DELETE CASCADE | original |
| `gerado_em` | TIMESTAMPTZ | Timestamp da geração | original |
| `gerado_por` | UUID | FK `core.usuarios` — quem executou | original |
| `psicologo_output_completo` | JSONB | Output bruto imutável do Agente de Psicologia | original |
| `psicologo_narrativa_aep` | TEXT | Narrativa AEP (campo auxiliar) | original |
| `psicologo_validado` | BOOLEAN DEFAULT false | Aprovação da análise de psicologia | original |
| `psicologo_validado_em` | TIMESTAMPTZ | Timestamp da aprovação | original |
| `psicologo_validado_por` | UUID | FK `core.usuarios` | original |
| `gestao_output_completo` | JSONB | Output bruto imutável do Agente de Gestão | original |
| `gestao_narrativa_relatorio` | TEXT | Narrativa relatório (campo auxiliar) | original |
| `gestao_validado` | BOOLEAN DEFAULT false | Aprovação da análise de gestão | original |
| `gestao_validado_em` | TIMESTAMPTZ | Timestamp da aprovação | original |
| `gestao_validado_por` | UUID | FK `core.usuarios` | original |
| `acoes_inventario` | JSONB | `{ "T01": { "psicologica": "...", "organizacional": "..." } }` | original |
| `status` | TEXT | `rascunho`/`validado`/`incorporado` — fluxo de incorporação | original |
| `incorporado_em` | TIMESTAMPTZ | Timestamp de incorporação | original |
| `ativa` | BOOLEAN DEFAULT true | ✅ Análise vigente por setor/aplicação | migration 020 |
| `versao_prompt` | TEXT DEFAULT 'v1.0' | ✅ Rastreabilidade do prompt | migration 020 |
| `status_validacao` | TEXT | ✅ pendente/aprovado/editado/rejeitado | migration 020 |
| `codigo_rejeicao` | TEXT | ✅ Taxonomia de 8 códigos | migration 020 |
| `output_psicologia_validado` | JSONB | ✅ Versão editada (nulo se sem edição) | migration 020 |
| `output_gestao_validado` | JSONB | ✅ Versão editada (nulo se sem edição) | migration 020 |
| `justificativa_validacao` | TEXT | ✅ Obrigatório quando editado/rejeitado | migration 020 |

> **Campos que NÃO existem no banco real** (documentação anterior estava errada): `output_psicologia`, `output_gestao`, `modelo_usado`, `validado` (global boolean).

**Constraints ativas:**
- `PRIMARY KEY (id)`
- ~~`UNIQUE (aplicacao_id, setor_id)`~~ — removida na migration 020
- `CREATE UNIQUE INDEX idx_analises_agente_ativa_unica WHERE ativa = true` — garante somente uma análise ativa por setor/aplicação
- `CHECK status IN ('rascunho', 'validado', 'incorporado')`
- `CHECK status_validacao IN ('pendente', 'aprovado', 'editado', 'rejeitado')`
- `CHECK codigo_rejeicao IN ('LINGUAGEM_CLINICA', 'INDIVIDUALIZACAO', ...)`

**Decisões arquiteturais (2026-05-18) — implementadas:**
- ✅ Cada nova execução do agente gera um **novo registro** (INSERT, não upsert)
- ✅ Análises anteriores são **preservadas** com `ativa = false` — nunca sobrescritas ou deletadas
- ✅ Somente **uma análise por setor/aplicação** pode ter `ativa = true` (índice parcial)
- ✅ Quando uma nova análise é gerada, a anterior tem `ativa = false` automaticamente
- Rollback de análise individual (reativar `ativa = true` em análise anterior): pendente na UI (Fase C)

### 1.2 Fluxo de validação — estado atual (2026-05-19)

**Fluxo anterior (upsert — ✅ substituído na Fase B):**
```
Executar Agentes → upsert em analises_agente (sobrescreve) → validado = false
→ Dra. Cláudia aprova → acoes_inventario preenchido → validado = true
→ Inventário lê acoes_inventario
```

**Fluxo atual implementado (Fase A + B concluídas):**
```
Executar Agentes
    ↓
UPDATE ativa = false nas análises anteriores do mesmo setor/aplicação
INSERT novo registro (ativa = true, status_validacao = 'pendente', gerado_por, versao_prompt)
    ↓
Dra. Cláudia revisa na aba A&A (carrega WHERE ativa = true)
Edita texto → acoes_inventario atualizado (UPDATE WHERE ativa = true)
    ↓
Inventário lê acoes_inventario da análise com ativa = true
    ↓
Análises anteriores permanecem com ativa = false — acessíveis, não deletadas
```

**Fluxo-alvo completo (após Fase C):**
```
Executar Agentes
    ↓
INSERT novo registro em analises_agente (ativa = true, validado = false)
Setar ativa = false em todos os registros anteriores do mesmo setor/aplicacao
    ↓
Dra. Cláudia revisa na aba A&A (vê a análise ativa)
Aprova / edita / rejeita
    ↓
acoes_inventario preenchido, validado = true (ou status_validacao granular)
    ↓
Inventário lê acoes_inventario WHERE ativa = true
    ↓
Análises anteriores permanecem no banco com ativa = false — acessíveis para consulta e rollback
```

### 1.3 Gaps — estado 2026-05-19

| Gap | Impacto | Status | Resolução |
|---|---|---|---|
| Upsert sobrescreve output anterior | Análise aprovada destruída por reexecução | ✅ Resolvido | INSERT + `ativa` (Fase B) |
| Sem campo `ativa` | Não há como distinguir análise vigente | ✅ Resolvido | Migration 020 |
| `UNIQUE (aplicacao_id, setor_id)` bloqueia múltiplos registros | Impede INSERT | ✅ Resolvido | Migration 020 — removida; substituída por índice parcial |
| Sem `versao_prompt` na tabela | Sem rastreabilidade do prompt | ✅ Resolvido | Migration 020 + VERSAO_PROMPT na Edge Function |
| Sem `gerada_por` | Sem rastreabilidade de quem executou | ✅ Resolvido | Campo existia; Edge Function passou a gravar via JWT |
| `validado` é boolean global | Não distingue aprovado/editado/rejeitado | ✅ Campo criado | `status_validacao` (migration 020) — UI ainda em Fase C |
| Sem justificativa de rejeição | Rejeições sem motivo | ✅ Campo criado | `justificativa_validacao` + `codigo_rejeicao` (migration 020) — UI em Fase C |
| `analises_agente` sem migration | Tabela sem versão controlada | ✅ Resolvido | Migration 018 (CREATE IF NOT EXISTS com schema real) |
| Sem tabela de versões de prompt | Prompts hardcoded | ✅ Resolvido | Migration 019 — `drps.versoes_prompt` criada; v1.0 e v1.1 registradas |
| GRANTs `service_role` sem migration | Não reproduzíveis | ✅ Resolvido | Migration 017 |
| `status_validacao` não atualizado na aprovação | UI não grava status ao aprovar ação | ⚠️ Pendente | Fase C — `aprovarAcaoInventario` precisa atualizar status |
| `validada_por`/`validada_em` nunca gravados | Sem rastreabilidade do validador | ⚠️ Pendente | Fase C — gravar usuário e timestamp na aprovação |
| Sem UI de histórico de análises | Análises com `ativa=false` não acessíveis | ⚠️ Pendente | Fase C — listar histórico e botão "Reativar" |
| `output_*_validado` sempre null | Edições humanas não separadas do output bruto | ⚠️ Pendente | Fase C — modal "aprovar com edição" |

---

## 2. Tipos de Memória

A plataforma opera com três tipos de memória com escopos distintos:

| Tipo | Escopo | Persistência | Estado atual |
|---|---|---|---|
| **Memória de sessão** | Uma chamada ao agente | Descartada após a resposta | ✅ Existe (runtime da Edge Function) |
| **Memória de aplicação** | Uma aplicação DRPS + setor | Enquanto o registro existir | ✅ Existe (`drps.analises_agente`) |
| **Memória de aprendizado** | Todo o sistema, todas as empresas | Permanente, versionada | ❌ Não existe — a criar |

Esses três tipos nunca se misturam. A memória de aprendizado contém padrões aprovados para o sistema — nunca dados de uma empresa específica.

---

## 3. Memória Temporária (de Sessão)

**Estado atual:** ✅ Implementada

Montada a cada chamada à Edge Function. Composta por:
- Escores DRPS por tópico e setor (calculados na Edge Function — nunca pela IA)
- Avaliação qualitativa de probabilidade (registrada pelo analista humano)
- Caracterização de processos e atividades do setor
- Indicadores de Saúde Ocupacional (5 blocos eSocial)
- Metadados da empresa: `razao_social`, `segmento`, `porte_empresa`, `regime_predominante`
- Controles psicossociais implantados pela empresa

**O que não entra:**
- Dados individuais identificáveis de colaboradores
- Histórico de análises anteriores
- Padrões de aprendizado do sistema

**Ciclo de vida:** criada no início da chamada → usada para montar o prompt → descartada. Nenhum estado persiste entre chamadas.

---

## 4. Memória Persistente de Aplicação

**Estado atual:** ✅ Implementada (Fase A + B concluídas — 2026-05-19)

### 4.1 O que existe — `drps.analises_agente`

Persiste o output completo de cada execução por setor/aplicação. Schema real documentado na seção 1.1.

**Imutabilidade garantida:** `psicologo_output_completo` e `gestao_output_completo` nunca recebem UPDATE após inserção. A Edge Function usa INSERT (não upsert). Análises anteriores são preservadas com `ativa = false`.

**Histórico de reexecuções:** vive na própria tabela. Registros com `ativa = false` são o histórico auditável.

### 4.2 O que foi implementado — migrations 017–020 (✅ executadas em 2026-05-19)

Campos a adicionar na tabela existente:

```sql
-- Rastreabilidade de quem gerou
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS gerada_por UUID REFERENCES core.usuarios(id) ON DELETE SET NULL;

-- Versão do prompt usada na geração
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS versao_prompt TEXT NOT NULL DEFAULT 'v1.0';

-- Status mais granular que o boolean validado
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS status_validacao TEXT
    CHECK (status_validacao IN ('pendente', 'aprovado', 'editado', 'rejeitado'))
    DEFAULT 'pendente';

-- Output validado (separado do bruto)
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS output_psicologia_validado JSONB;
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS output_gestao_validado JSONB;

-- Quem validou e quando
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS validada_por UUID REFERENCES core.usuarios(id) ON DELETE SET NULL;
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS validada_em TIMESTAMPTZ;

-- Justificativa quando rejeitado ou editado
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS justificativa_validacao TEXT;
```

**Regra de migração de dados:** ao executar essa migration, todos os registros existentes com `validado = true` devem receber `status_validacao = 'aprovado'`; os com `validado = false` recebem `status_validacao = 'pendente'`.

---

## 5. Output Original da IA

**Princípio inviolável:** os campos `psicologo_output_completo` e `gestao_output_completo` são imutáveis após a primeira gravação.

**Estado atual:** ✅ Implementado (Fase B — 2026-05-19)

**Por que isso importa:**
- Auditabilidade legal (NR-1): rastreabilidade entre documento técnico e análise original
- Base de dados para aprendizado supervisionado futuro
- Detecção de deriva: comparar outputs ao longo do tempo exige a versão original intacta

**Regra prática:** nunca usar `UPDATE psicologo_output_completo` ou `UPDATE gestao_output_completo`. Edições humanas vão para `output_psicologia_validado` e `output_gestao_validado` (campos existem desde migration 020; UI de preenchimento pendente na Fase C).

**Como está garantido:** a Edge Function usa INSERT (não UPDATE). Cada reexecução cria um novo registro. O registro anterior tem `ativa = false` mas permanece intacto no banco.

**Tabela histórica separada:** não necessária — o histórico vive na própria `analises_agente` com `ativa = false`.

---

## 6. Output Validado pelo Humano

**Estado atual:** validação parcial — apenas `acoes_inventario` (textos aprovados para o inventário) e `validado: boolean`.

**O que precisa existir após migration 017:**

| Campo | Tipo | Descrição |
|---|---|---|
| `output_psicologia_validado` | JSONB | Versão editada do output (nulo se aprovado sem alteração) |
| `output_gestao_validado` | JSONB | Versão editada do output (nulo se aprovado sem alteração) |
| `status_validacao` | TEXT | `pendente` → `aprovado` \| `editado` \| `rejeitado` |
| `validada_por` | UUID | FK para `core.usuarios` |
| `validada_em` | TIMESTAMPTZ | Timestamp da validação |
| `justificativa_validacao` | TEXT | Obrigatório quando `editado` ou `rejeitado` |

**Fluxo de validação após migration:**

```
output bruto → Dra. Cláudia revisa
    ├── Aprovado sem edição → status_validacao = 'aprovado', validada_por, validada_em
    ├── Aprovado com edição → status_validacao = 'editado'
    │       + output_*_validado preenchido
    │       + justificativa_validacao obrigatória
    └── Rejeitado → status_validacao = 'rejeitado'
            + justificativa_validacao obrigatória
            + código de rejeição (seção de Correções Rejeitadas)
```

Somente análises com `status_validacao IN ('aprovado', 'editado')` alimentam documentos exportáveis.

---

## 7. Correções Rejeitadas

**Estado atual:** ❌ Não existe — rejeições não são registradas.

**O que precisa ser criado:** campo `codigo_rejeicao` em `analises_agente` + tabela de taxonomia.

**Taxonomia de motivos de rejeição:**

| Código | Descrição |
|---|---|
| `LINGUAGEM_CLINICA` | Uso de termos clínicos individuais (regra violada) |
| `INDIVIDUALIZACAO` | Output identificou ou sugeriu intervenção em indivíduo |
| `PRESCRICAO_EXCESSIVA` | Ação proposta excede o escopo psicossocial |
| `INCONSISTENCIA_DADOS` | Output contradiz os escores calculados |
| `EAD_COMO_PRINCIPAL` | Programa EAD proposto como intervenção principal |
| `PROPORCAO_INCORRETA` | Proporção ação psicológica / organizacional inadequada |
| `QUALIDADE_INSUFICIENTE` | Análise superficial ou genérica demais |
| `OUTRO` | Requer justificativa obrigatória no campo texto |

Rejeições com código `OUTRO` sem `justificativa_validacao` não devem ser aceitas pelo sistema.

**Valor das rejeições:** uma rejeição registrada com código e justificativa é dado de treinamento de igual valor a uma aprovação. Sem registro, o sinal se perde.

---

## 8. Versionamento de Aprendizado

**Estado atual:** ✅ Infraestrutura criada (migration 019 — 2026-05-19). Versões v1.0 e v1.1 registradas.

**Versão ativa dos prompts:** `v1.1` — filtro Médio/Alto/Crítico, limites de concisão, sem parade de frameworks. Commit `e758687`, deploy versão 16.

**Versão anterior:** `v1.0` — `ativa = false`, registrada para auditoria e rollback.

### 8.1 Tabela `drps.versoes_prompt` — ✅ criada

```sql
-- Estrutura criada via migration 019
-- Campos: id, versao, tipo_agente, modelo_ia, ativa, notas, criada_em, criada_por
-- UNIQUE (versao, tipo_agente)
```

**Estado atual das versões:**

| versao | tipo_agente | ativa | notas |
|---|---|---|---|
| v1.0 | psicologia | false | Versão inicial — commit cbeef77 |
| v1.0 | gestao | false | Versão inicial — commit cbeef77 |
| v1.1 | psicologia | true | Filtro Médio/Alto/Crítico + concisão — commit e758687 |
| v1.1 | gestao | true | Filtro Médio/Alto/Crítico + concisão — commit e758687 |

**Nota:** `drps.versoes_prompt` armazena notas e metadados. O texto completo do prompt vive no código (`index.ts`) versionado pelo Git — o banco não armazena o texto integral do prompt (`prompt_sistema` não foi incluído na migration para evitar duplicação com o Git).

### 8.2 Ciclo de vida de uma versão de prompt

```
Acumulação de correções validadas (mínimo: 5 aprovadas do mesmo tipo)
    ↓
Revisão deliberada: Dra. Cláudia + Júnior decidem incorporar
    ↓
Novo registro em drps.versoes_prompt (ex: v1.0 → v1.1)
    ↓
Versão anterior marcada: ativa = false (nunca deletada)
    ↓
Testes em análises de referência conhecidas antes do deploy
    ↓
Deploy da nova versão na Edge Function
    ↓
Campo versao_prompt em analises_agente passa a registrar a nova versão
```

**Semântica de versionamento:**
- `minor` (v1.0 → v1.1): ajustes de linguagem, incorporação de correções sem mudança de estrutura JSON
- `major` (v1.x → v2.0): mudança no schema do JSON de output, novos frameworks, novos agentes

---

## 9. Rollback

**Estado atual:** ❌ Não existe mecanismo formal.

**Quando rollback é necessário:**
- Taxa de rejeição da nova versão de prompt supera a taxa da versão anterior após N análises
- Aparecimento de rejeições `INDIVIDUALIZACAO` ou `LINGUAGEM_CLINICA` pós-incorporação
- Deriva interpretativa detectada (seção 13)
- Inconsistência nos documentos técnicos exportados

**Processo de rollback:**

1. Identificar a versão estável anterior em `drps.versoes_prompt`
2. Marcar a versão problemática: `ativa = false`, `notas = 'deprecada — motivo: ...'`
3. Reativar a versão anterior: `ativa = true`
4. Atualizar a Edge Function para usar o prompt da versão reativada e fazer deploy
5. Registrar o evento com: quem fez, quando, por quê

**Garantia:** rollback nunca apaga dados. Análises geradas com a versão problemática permanecem no banco com `versao_prompt` rastreando qual prompt as originou.

---

## 10. Isolamento entre Agentes

**Estado atual:** ✅ Implementado — os dois agentes rodam na mesma Edge Function e produzem outputs separados em campos distintos (`psicologo_output_completo` e `gestao_output_completo`), compartilhando uma única linha na tabela.

**Princípio a manter na evolução:**

| Dimensão | Agente de Psicologia | Agente de Gestão |
|---|---|---|
| Domínio | Interpretação psicossocial (9 frameworks) | Impacto financeiro, risco operacional |
| Versão de prompt | Independente | Independente |
| Correções aprendidas | Só de `tipo_agente = 'psicologia'` | Só de `tipo_agente = 'gestao'` |
| Tabela de versões | Particionada por `tipo_agente` | Particionada por `tipo_agente` |

**Regra crítica:** uma correção aprovada para o Agente de Gestão não pode influenciar o Agente de Psicologia, mesmo que tratem do mesmo tópico DRPS.

O modo `ambos` mantém o isolamento — outputs são gravados em campos separados na mesma linha, versionamento é independente por agente.

---

## 11. Critérios para Transformar Correções em Aprendizado

**Estado atual:** ❌ Não existe processo formal.

Uma correção se torna **candidata a aprendizado** quando:

| Critério | Threshold |
|---|---|
| Mesma correção aprovada por Dra. Cláudia em N análises diferentes | N ≥ 5 |
| Aplicável a ≥ 2 setores distintos | — |
| Não é específica de uma empresa ou segmento | — |
| Não contradiz os 9 frameworks de referência do Agente de Psicologia | — |
| Rejeição com mesmo código em ≥ 3 análises do mesmo tipo de tópico | — |

Uma correção **nunca se torna aprendizado** quando:
- Feita por apenas um analista sem revisão do segundo (Cláudia ou Júnior)
- Refere-se a nome de empresa, setor ou colaborador específico
- Contradiz as regras fixas de governança (ex: delegar cálculo à IA)
- Foi marcada como `OUTRO` sem justificativa
- É resultado de preferência estilística pontual, não de erro sistemático

---

## 12. O Que Nunca Deve Ser Aprendido Automaticamente

Independentemente do número de correções acumuladas:

1. **Cálculo de escores ou limiares** — o core determinístico é inviolável
2. **Avaliação de probabilidade** — decisão exclusivamente humana
3. **Identificação de indivíduos** — proibido por design e por LGPD
4. **Prescrição de afastamento ou diagnóstico clínico** — fora do escopo
5. **Inferências sobre empresa específica** — aprendizado é do sistema, não de uma empresa
6. **Mudanças no schema JSON de output** — exigem `major version` explícita
7. **Qualquer padrão derivado de menos de 3 análises aprovadas**
8. **Regras de negócio ou precificação da SYNTHESIS**

---

## 13. Fluxo de Validação Humana

**Estado atual:** ✅ Parcialmente implementado (Fase 1) — validação por boolean, sem log de edições.

### Fluxo atual — Fase A + B implementadas (2026-05-19)

```
Agentes geram output
    ↓
UPDATE ativa = false nos registros anteriores do setor
INSERT novo registro (ativa = true, status_validacao = 'pendente', gerado_por, versao_prompt)
    ↓
Dra. Cláudia revisa na aba A&A (carrega análise WHERE ativa = true)
    ↓
Edita textos → acoes_inventario atualizado (UPDATE WHERE ativa = true)
    ↓
Inventário lê acoes_inventario
```

**O que ainda falta para o fluxo completo (Fase C):**
- status_validacao não é atualizado ao aprovar ações individuais
- validada_por e validada_em não são gravados
- Sem UI para visualizar histórico (análises ativa=false)
- Sem modal de rejeição com codigo_rejeicao

### Fluxo-alvo completo (após Fase C)

```
Agentes geram output → gravado (status_validacao = 'pendente', gerada_por, versao_prompt)
    ↓
Dra. Cláudia revisa na aba A&A
    ├── Aprovado → status_validacao = 'aprovado', validada_por, validada_em
    ├── Editado → status_validacao = 'editado'
    │       output_*_validado preenchido, justificativa obrigatória
    │       acoes_inventario preenchido com versão editada
    └── Rejeitado → status_validacao = 'rejeitado'
            codigo_rejeicao + justificativa obrigatórios
            acoes_inventario não preenchido
    ↓
Júnior revisa documentos antes de exportar (segunda validação)
    ↓
Somente 'aprovado' e 'editado' alimentam Inventário, AEP, GRO/MSAR, Relatório DRPS
    ↓
Correções 'editado' e 'rejeitado' acumulam em fila de revisão para decisão de aprendizado
    ↓
Dra. Cláudia + Júnior revisam fila periodicamente (critérios: seção 11)
    ↓
Decisão deliberada: incorporar ao prompt (nova versão) ou descartar
```

**Ponto de controle:** nenhum output da IA aparece em documentos exportáveis sem `status_validacao IN ('aprovado', 'editado')`.

---

## 14. Riscos de Deriva Interpretativa

**Estado atual:** ❌ Sem mecanismo de detecção.

| Risco | Causa | Prevenção |
|---|---|---|
| **Deriva por acumulação** | Muitas correções pequenas que individualmente parecem razoáveis mas coletivamente mudam o perfil | Revisar o perfil do agente a cada versão major, não só correção a correção |
| **Deriva por viés de segmento** | Muitas análises de um mesmo segmento tornam o agente especialista naquele segmento e pior nos demais | Balancear amostras por segmento ao decidir incorporar correções |
| **Deriva por preferência de analista** | Estilo pessoal influenciando o sistema de forma não intencional | Exigir justificativa técnica para toda correção; revisar padrões periodicamente |
| **Deriva por prompt injection** | Dados de entrada (caracterizações, indicadores SO) com linguagem que influencia o output | Sanitizar inputs antes de incluir no prompt |
| **Deriva por atualização de modelo** | Nova versão do Claude API altera comportamento com o mesmo prompt | Registrar `modelo_ia` em toda análise; testar nova versão antes de adotar |

**Protocolo de detecção de deriva:**

A cada trimestre ou 50 análises aprovadas (o que ocorrer primeiro):
1. Selecionar 5 análises de referência com outputs já validados e aprovados
2. Rodar os mesmos inputs na versão atual do agente
3. Comparar outputs com os de referência
4. Divergência semântica relevante → iniciar revisão de versão de prompt

---

## 15. Regras para Futuras Tabelas no Supabase

### Tabelas — estado 2026-05-19

| Tabela | Status | Migration | Propósito |
|---|---|---|---|
| `drps.versoes_prompt` | ✅ Criada | 019 | Versionamento de prompts |
| `drps.analises_agente` | ✅ Documentada + expandida | 018 + 020 | Histórico de análises com `ativa` |
| `drps.analises_agente_bkp_20260518` | ✅ Criada (snapshot) | SQL manual | Backup antes da Fase A |
| `drps.analises_agente_historico` | ❌ Não necessária | — | Histórico vive na própria `analises_agente` com `ativa=false` |
| `drps.validacoes_agente` | ❌ Pendente | 021 (planejada) | Log append-only de validações humanas — Fase D |
| `drps.correcoes_aprendizado` | ❌ Pendente | 022 (planejada) | Fila de candidatos a aprendizado — Fase D |

### Regras de design para todas essas tabelas

**Campos obrigatórios:**
```sql
id             UUID PRIMARY KEY DEFAULT gen_random_uuid()
criada_em      TIMESTAMPTZ NOT NULL DEFAULT now()
criada_por     UUID REFERENCES core.usuarios(id)
tipo_agente    TEXT NOT NULL CHECK (tipo_agente IN ('psicologia', 'gestao'))
versao_prompt  TEXT NOT NULL
```

**Imutabilidade:** campos de output original nunca recebem `UPDATE` após inserção. Use `INSERT` para registrar novos estados.

**Isolamento por agente:** toda tabela de aprendizado tem `tipo_agente` como coluna obrigatória e primeira coluna em índices compostos.

**Sem dados individuais:** nenhuma tabela de aprendizado armazena `colaborador_id`. Unidade mínima: `setor_id + aplicacao_id`.

**Rastreabilidade:** toda linha referencia `analise_id` (FK para `drps.analises_agente`). Sem orphan records.

**Exemplo — `drps.analises_agente_historico`:**
```sql
CREATE TABLE drps.analises_agente_historico (
  id                   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  analise_id           UUID NOT NULL REFERENCES drps.analises_agente(id) ON DELETE RESTRICT,
  tipo_agente          TEXT NOT NULL CHECK (tipo_agente IN ('psicologia', 'gestao')),
  versao_prompt        TEXT NOT NULL,
  modelo_ia            TEXT NOT NULL,
  output_json          JSONB NOT NULL,   -- output original imutável desta execução
  gerada_por           UUID REFERENCES core.usuarios(id),
  gerada_em            TIMESTAMPTZ NOT NULL DEFAULT now()
);
```

### GRANTs obrigatórios — ✅ formalizados na migration 017

Toda nova migration de tabelas nos schemas `drps` e `core` deve incluir:

```sql
GRANT USAGE ON SCHEMA drps TO service_role;
GRANT ALL ON ALL TABLES IN SCHEMA drps TO service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA drps TO service_role;
```

---

## Referência Rápida — Princípios Invioláveis

| Princípio | Estado |
|---|---|
| Output original da IA: imutável após gravação | ✅ Garantido — INSERT puro, sem UPDATE nos campos de output |
| Validação humana obrigatória antes de exportar | ⚠️ Parcial — acoes_inventario funciona; status granular pendente (Fase C) |
| Aprendizado nunca automático — sempre deliberado | ✅ Por design — versoes_prompt com ciclo deliberado implementado |
| Isolamento de agentes: correções de psicologia não influenciam gestão | ✅ Implementado — campos separados, versoes_prompt por tipo_agente |
| Core determinístico: cálculo nunca delegado à IA | ✅ Implementado e mantido |
| Dados individuais: nunca no ciclo de aprendizado | ✅ Por design |
| Rollback sempre possível — nenhuma versão apagada | ✅ Parcial — análises com ativa=false preservadas; versões de prompt preservadas; botão "Reativar" pendente na UI |
| Deriva: monitorada ativamente | ❌ Sem mecanismo automático — protocolo trimestral documentado, sem infraestrutura |

---

*Documento criado em 2026-05-18. Atualizado em 2026-05-19 após conclusão das Fases A e B.*
*Próxima revisão recomendada: após implementação da Fase C (UI de validação granular).*
