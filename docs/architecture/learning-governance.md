# Governança de Memória e Aprendizado Supervisionado dos Agentes

**Documento:** `docs/architecture/learning-governance.md`
**Criado em:** 2026-05-18
**Estado documentado em:** 2026-05-18
**Escopo:** Agente de Psicologia Organizacional + Agente de Gestão Organizacional
**Referências:** `Spec.md` (Fase 1 concluída), `supabase/functions/agente-psicossocial/index.ts`, `migrations/`

---

## Objetivo

Definir como os agentes de IA podem evoluir com validações e correções humanas sem gerar aprendizado caótico, perda de rastreabilidade ou deriva interpretativa.

O aprendizado supervisionado nesta plataforma **não é automático**. Cada sinal de aprendizado passa por validação humana deliberada antes de influenciar futuras análises.

---

## 1. Estado Atual — 2026-05-18

### 1.1 O que está implementado

**Edge Function:** `supabase/functions/agente-psicossocial/index.ts`
- Dois agentes em uma função: Psicologia Organizacional + Gestão Organizacional
- Modelo: `claude-sonnet-4-5`
- Comunicação: streaming SSE (`text/event-stream`)
- Modos: `psicologia` | `gestao` | `ambos`
- Deploy: Supabase Pro (`fmlsvuxvicqvqyeedoth`), wall-clock 400s

**Tabela `drps.analises_agente`** (criada manualmente — sem migration em arquivo):

| Campo | Tipo | Descrição |
|---|---|---|
| `aplicacao_id` | UUID | FK para `drps.aplicacoes` |
| `setor_id` | UUID | FK para `drps.setores` |
| `output_psicologia` | JSONB | Output bruto do Agente de Psicologia |
| `output_gestao` | JSONB | Output bruto do Agente de Gestão |
| `modelo_usado` | TEXT | `'claude-sonnet-4-5'` |
| `gerado_em` | TIMESTAMPTZ | Timestamp da geração |
| `validado` | BOOLEAN | `false` → gerado / `true` → aprovado por Dra. Cláudia |
| `acoes_inventario` | JSONB | Preenchido após validação: `{ "T01": { "psicologica": "...", "organizacional": "..." } }` |

**Constraint atual:** `UNIQUE (aplicacao_id, setor_id)` — será removida. Ver decisões arquiteturais abaixo.

**Decisões arquiteturais (2026-05-18):**
- Cada nova execução do agente gera um **novo registro** (INSERT, não upsert)
- Análises anteriores são **preservadas** — nunca sobrescritas ou deletadas
- Somente **uma análise por setor/aplicação** pode ter `ativa = true` — essa é a que alimenta os documentos
- Quando uma nova análise é gerada, a anterior tem `ativa` setado para `false` automaticamente
- O analista pode reativar uma análise anterior (rollback de análise) sem perder a mais recente
- O campo `ativa` será adicionado via migration; a constraint `UNIQUE` será removida na mesma migration

### 1.2 Fluxo atual de validação (Fase 1) e fluxo-alvo

**Fluxo atual (upsert — a ser substituído):**
```
Executar Agentes → upsert em analises_agente (sobrescreve) → validado = false
→ Dra. Cláudia aprova → acoes_inventario preenchido → validado = true
→ Inventário lê acoes_inventario
```

**Fluxo-alvo (após migrations):**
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

### 1.3 Gaps identificados — o que NÃO existe hoje

| Gap | Impacto | Prioridade | Resolução |
|---|---|---|---|
| Upsert sobrescreve output anterior | Análise aprovada pode ser destruída por reexecução | ~~Alta~~ | ✅ Resolvido por decisão arquitetural: INSERT + campo `ativa` |
| Sem campo `ativa` | Não há como distinguir análise vigente das anteriores | Alta | Migration 020 |
| `UNIQUE (aplicacao_id, setor_id)` impede múltiplos registros | Bloqueia o INSERT de nova análise | Alta | Remover na migration 020 |
| Sem `versao_prompt` na tabela | Não é possível rastrear qual prompt gerou cada análise | Alta | Migration 020 |
| Sem `gerada_por` | Sem rastreabilidade de quem acionou o agente | Alta | Migration 020 |
| `validado` é boolean | Não distingue aprovado / editado / rejeitado | Alta | Migration 020 |
| Sem justificativa de rejeição | Rejeições não têm motivo registrado | Média | Migration 020 |
| `analises_agente` sem migration | Tabela existe em produção sem versão controlada | Média | Migration 018 |
| Sem tabela de versões de prompt | Prompts hardcoded na Edge Function | Alta | Migration 019 |
| GRANTs `service_role` sem migration | Aplicados manualmente — não reproduzíveis | Média | Migration 017 |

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

**Estado atual:** ✅ Parcialmente implementada — gaps identificados na seção 1.3

### 4.1 O que existe — `drps.analises_agente`

Persiste o output completo de cada chamada ao agente por setor/aplicação. Estrutura atual documentada na seção 1.1.

**Limitação crítica:** o upsert `onConflict: 'aplicacao_id,setor_id'` substitui o output anterior. Se o agente for reexecutado para o mesmo setor, o output anterior se perde.

### 4.2 O que precisa ser criado — migration `017_analises_agente_governanca.sql`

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

**Princípio inviolável:** os campos `output_psicologia` e `output_gestao` são imutáveis após a primeira gravação.

**Por que isso importa:**
- Auditabilidade legal (NR-1): rastreabilidade entre documento técnico e análise original
- Base de dados para aprendizado supervisionado futuro
- Detecção de deriva: comparar outputs ao longo do tempo exige a versão original intacta

**Regra prática:** nunca usar `UPDATE output_psicologia` ou `UPDATE output_gestao` para registrar edições humanas. As edições vão para `output_psicologia_validado` e `output_gestao_validado` (campos a criar, seção 4.2).

**Problema atual:** o upsert atual `onConflict: 'aplicacao_id,setor_id'` **substitui o output original** se o agente for reexecutado. Isso viola o princípio de imutabilidade.

**Solução a implementar:** histórico de reexecuções em tabela separada (`drps.analises_agente_historico` — seção 14).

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

**Estado atual:** ❌ Não existe — prompts estão hardcoded na Edge Function sem controle de versão.

**Versão atual implícita dos prompts:** `v1.0` (hardcoded em `index.ts`, commit `cbeef77`, 2026-05-17).

### 8.1 O que precisa ser criado — tabela `drps.versoes_prompt`

```sql
CREATE TABLE drps.versoes_prompt (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  versao         TEXT NOT NULL UNIQUE,      -- ex: 'v1.0', 'v1.1', 'v2.0'
  tipo_agente    TEXT NOT NULL CHECK (tipo_agente IN ('psicologia', 'gestao')),
  prompt_sistema TEXT NOT NULL,             -- texto completo do system prompt
  modelo_ia      TEXT NOT NULL,             -- ex: 'claude-sonnet-4-5'
  ativa          BOOLEAN NOT NULL DEFAULT true,
  notas          TEXT,                      -- o que mudou e por quê
  criada_em      TIMESTAMPTZ NOT NULL DEFAULT now(),
  criada_por     UUID REFERENCES core.usuarios(id)
);
```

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

**Estado atual:** ✅ Parcialmente — os dois agentes rodam na mesma Edge Function e produzem outputs separados (`output_psicologia` e `output_gestao`), mas compartilham uma única linha na tabela.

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

### Fluxo atual (Fase 1)

```
Agentes geram output → gravado em analises_agente (validado = false)
    ↓
Dra. Cláudia revisa na aba A&A
    ↓
Edita textos → acoes_inventario preenchido → validado = true
    ↓
Inventário lê acoes_inventario
```

### Fluxo-alvo (após migration 017)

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

### Tabelas a criar (ordem recomendada)

| Tabela | Depende de | Propósito |
|---|---|---|
| `drps.versoes_prompt` | — | Versionamento de prompts dos agentes |
| Migration `017` (ALTER TABLE) | `drps.versoes_prompt` | Adicionar campos de governança a `analises_agente` |
| `drps.analises_agente_historico` | Migration `017` | Histórico de reexecuções (preserva outputs anteriores) |
| `drps.validacoes_agente` | Migration `017` | Log detalhado de cada ato de validação humana |
| `drps.correcoes_aprendizado` | `drps.validacoes_agente` | Fila de correções candidatas a incorporação |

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

### GRANTs obrigatórios (pendente desde Spec Teste 1)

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
| Output original da IA: imutável após gravação | ⚠️ Violado atualmente pelo upsert — a corrigir na migration 017 |
| Validação humana obrigatória antes de exportar | ✅ Implementado (boolean) — a evoluir para status granular |
| Aprendizado nunca automático — sempre deliberado | ✅ Por design — sem infraestrutura ainda |
| Isolamento de agentes: correções de psicologia não influenciam gestão | ✅ Por design |
| Core determinístico: cálculo nunca delegado à IA | ✅ Implementado e mantido |
| Dados individuais: nunca no ciclo de aprendizado | ✅ Por design |
| Rollback sempre possível — nenhuma versão apagada | ❌ Sem infraestrutura ainda |
| Deriva: monitorada ativamente | ❌ Sem infraestrutura ainda |

---

*Documento criado em 2026-05-18. Próxima revisão recomendada: após implementação da migration 017 e tabela `drps.versoes_prompt`.*
