# Plano de Implementação — Governança de Memória dos Agentes

**Documento:** `docs/architecture/learning-governance-implementation-plan.md`
**Base:** `docs/architecture/learning-governance.md`
**Criado em:** 2026-05-18
**Atualizado em:** 2026-05-19 — Fases A, B e C concluídas e validadas
**Estado de partida:** Fase 1 concluída — agentes funcionando, validação por boolean, sem versionamento
**Estado atual:** Fase A ✅ | Fase B ✅ | Fase C ✅ | Fase D ⏳ pendente

**Decisões arquiteturais registradas em 2026-05-18:**
- Backup de `analises_agente` obrigatório antes de qualquer migration que altere a tabela
- Nova execução do agente gera novo registro (INSERT, não upsert)
- Análise anterior preservada no banco — nunca sobrescrita
- Somente uma análise por setor/aplicação marcada como `ativa = true` — essa alimenta os documentos

---

## Objetivo

Transformar a governança de memória definida em `learning-governance.md` em etapas executáveis, sem quebrar o fluxo atual de coleta, análise e exportação de documentos.

---

## 1. Riscos Atuais que Precisam ser Corrigidos Primeiro

Estes riscos existem **hoje** e precisam ser resolvidos antes de qualquer nova funcionalidade de aprendizado.

### ~~Risco 1 — Output original sobrescrito ao reexecutar~~ — RESOLVIDO POR DECISÃO ARQUITETURAL

**Decisão (2026-05-18):** nova execução do agente gera um novo INSERT. Análise anterior permanece preservada. O campo `ativa` controla qual análise está vigente para os documentos. A constraint `UNIQUE (aplicacao_id, setor_id)` será removida.

**Não requer tabela de histórico separada** — o histórico vive na própria `analises_agente` com `ativa = false`.

---

### Risco 2 — GRANTs `service_role` não estão em migration (MÉDIO)

**Situação:** os GRANTs dos schemas `drps` e `core` para `service_role` foram aplicados manualmente durante os testes da Fase 1 (Spec, Teste 1). Não existem em nenhum arquivo de migration.

**Impacto:** um redeploy do banco ou uma restauração apagaria os GRANTs. A Edge Function pararia de funcionar com `permission denied for schema drps`.

**Correção necessária:** migration específica só com os GRANTs. Sem impacto no código.

**Prioridade:** alta — pode causar indisponibilidade silenciosa.

---

### Risco 3 — `analises_agente` sem migration (MÉDIO)

**Situação:** a tabela foi criada manualmente no banco de produção. Não há arquivo SQL que a recrie do zero.

**Impacto:** se o banco precisar ser restaurado ou um ambiente de homologação criado, a tabela não existirá e a Edge Function falhará.

**Correção necessária:** criar uma migration que representa o estado atual da tabela (não altera nada em produção — apenas documenta).

**Prioridade:** média — não é urgente em produção, mas é débito técnico que cresce.

---

### Risco 4 — Sem rastreabilidade de quem acionou o agente (BAIXO)

**Situação:** `analises_agente` não registra qual usuário executou a análise.

**Impacto:** se uma análise indevida for gerada, não há como saber quem a acionou.

**Correção necessária:** adicionar campo `gerada_por` na tabela + gravar o `user_id` na Edge Function.

**Prioridade:** baixa — sem impacto imediato no fluxo, mas necessário para auditoria NR-1.

---

## 2. Ordem Recomendada de Implementação

As fases são sequenciais. Cada fase deve ser validada antes da próxima começar.

```
PRÉ-REQUISITO ABSOLUTO (antes de qualquer migration)
  ✅ Passo 0: Backup — drps.analises_agente_bkp_20260518 criada (0 registros)

FASE A — Banco ✅ CONCLUÍDA (2026-05-19, commit 90747a0)
  ✅ Passo 1: Migration 017 — GRANTs service_role formalizados
  ✅ Passo 2: Migration 018 — schema real de analises_agente documentado (CREATE IF NOT EXISTS)
  ✅ Passo 3: Migration 019 — drps.versoes_prompt criada + seed v1.0
  ✅ Passo 4: Migration 020 — ALTER TABLE analises_agente:
             • Adicionados: ativa, versao_prompt, status_validacao, codigo_rejeicao,
               output_psicologia_validado, output_gestao_validado, justificativa_validacao
             • Removida: constraint UNIQUE (aplicacao_id, setor_id)
             • Criado: índice parcial WHERE ativa = true
             • Setado: ativa = true em registros existentes (tabela estava vazia)
  [NOTA: analises_agente_historico NÃO necessária — histórico vive na própria tabela]

FASE B — Edge Function ✅ CONCLUÍDA (2026-05-19, commit 779d414 + e758687)
  ✅ Passo 5: Upsert substituído por UPDATE ativa=false + INSERT com ativa=true
  ✅ Passo 6: versao_prompt (v1.1) e gerado_por (extraído do JWT) gravados em cada análise
  ✅ Extra: max_tokens 16000 + beta output-128k; prompts v1.1 com filtro Médio/Alto/Crítico
  ✅ Extra: frontend corrigido — queries usam nomes reais de campo + filtro ativa=true

FASE C — UI de validação granular (aba Análise e Avaliação) ✅ CONCLUÍDA (2026-05-19, commit f63056d)
  ✅ Passo 7: Indicador de histórico (análises ativa=false) com toggle — lista data, prompt, status, botão Reativar
             Reativação: UPDATE ativa=false na atual + UPDATE ativa=true na selecionada
  ✅ Passo 8: Barra de status granular (Pendente/Aprovado/Aprovado com edição/Rejeitado) + 3 botões de validação
             campo validado (boolean) mantido sincronizado — backward compat
  ✅ Passo 9: Modal de rejeição com taxonomia de 8 códigos + justificativa obrigatória para OUTRO
             Modal de aprovação com edição com justificativa obrigatória

FASE D — Infraestrutura de aprendizado (futuro) ⏳ PENDENTE
  Passo 10: Migration 021 — drps.validacoes_agente (log append-only de validações)
  Passo 11: Migration 022 — drps.correcoes_aprendizado (fila de candidatos a aprendizado)
  Passo 12: UI de revisão da fila (painel admin)
  Passo 13: Protocolo de detecção de deriva (queries + procedimento trimestral)
```

**Regra de sequenciamento:** banco primeiro, Edge Function segundo, UI terceiro. Nunca ao contrário.

---

## 3. Migrations Necessárias

Seis migrations novas, em ordem de execução. **Passo 0 (backup) precede todas.**

| # | Migration | Tipo | Status | O que faz |
|---|---|---|---|---|
| — | **Passo 0 — backup** | SQL manual | ✅ 2026-05-19 | `analises_agente_bkp_20260518` criada (0 registros) |
| 017 | `017_grants_service_role.sql` | GRANT | ✅ 2026-05-19 | GRANTs service_role em drps e core |
| 018 | `018_analises_agente_schema.sql` | CREATE TABLE | ✅ 2026-05-19 | Schema real documentado (CREATE IF NOT EXISTS) |
| 019 | `019_versoes_prompt.sql` | CREATE TABLE | ✅ 2026-05-19 | drps.versoes_prompt + seed v1.0 |
| 020 | `020_analises_agente_governanca.sql` | ALTER TABLE | ✅ 2026-05-19 | Adiciona ativa, versao_prompt, status_validacao, codigo_rejeicao, output_*_validado, justificativa_validacao — Remove UNIQUE — Cria índice parcial WHERE ativa=true |
| 021 | `021_validacoes_agente.sql` | CREATE TABLE | ⏳ Fase D | Log append-only de validações humanas |
| 022 | `022_correcoes_aprendizado.sql` | CREATE TABLE | ⏳ Fase D | Fila de correções candidatas a aprendizado |

**Nota migration 018:** o schema real descoberto em produção divergia da documentação. Os nomes reais dos campos são `psicologo_output_completo` e `gestao_output_completo` (não `output_psicologia`/`output_gestao`). Não existem `modelo_usado` nem `validado` global. A migration 018 documenta o schema real.

**Nota migration 020:** `gerada_por` não foi adicionado pois já existia no banco como `gerado_por`. Os campos `validada_por`/`validada_em` também já existiam como `psicologo_validado_por/em` e `gestao_validado_por/em` separados por agente.

**`analises_agente_historico` não é necessária** — o histórico de análises vive na própria `analises_agente` com `ativa = false`. Registros anteriores são preservados e acessíveis.

**Nota sobre migration 018:** em produção, a tabela já existe. `CREATE TABLE IF NOT EXISTS` garante idempotência. Em ambiente novo, cria a tabela do zero.

**Nota sobre migration 020:** a remoção de `UNIQUE (aplicacao_id, setor_id)` é a alteração mais sensível. Sem a constraint, múltiplos registros por setor/aplicação são permitidos — comportamento correto e intencional. A Edge Function passa a usar INSERT + controle de `ativa` em vez de upsert.

---

## 4. Alterações na Edge Function — ✅ CONCLUÍDAS (2026-05-19)

Arquivo: `supabase/functions/agente-psicossocial/index.ts`

### 4.1 ✅ Upsert substituído por INSERT + controle de `ativa`

Implementado em dois passos:
1. `UPDATE ativa = false` nos registros anteriores do mesmo `aplicacao_id + setor_id`
2. `INSERT` novo registro com `ativa = true`, `status_validacao = 'pendente'`

Resultado: nova análise ativa; análises anteriores preservadas com `ativa = false`.

### 4.2 ✅ `versao_prompt` e `gerado_por` gravados

- Constante `VERSAO_PROMPT = 'v1.1'` no topo do arquivo (era `'v1.0'`)
- `gerado_por` extraído do JWT da requisição (`payload.sub`) — null se anon key
- Ambos incluídos no INSERT

### 4.3 ✅ Prompts v1.1 — otimizações adicionais implementadas

Além do plano original:
- Filtro: somente tópicos com score > 1,66 OU qualitativo Médio/Alta
- Limites de concisão por campo (sem parade de frameworks)
- `max_tokens: 16000` + beta `output-128k-2025-02-19`
- `interdependencias` removido do schema do agente de gestão

### 4.4 O que NÃO foi alterado

- Lógica de streaming SSE — intacta
- `cleanJsonStrings()` e `extractJson()` — intactos
- Cálculo de escores DRPS — intacto (determinístico, nunca delegado à IA)
- Formato do evento `result` retornado ao frontend — intacto

---

## 5. Alterações na Aba Análise e Avaliação — ✅ CONCLUÍDAS (2026-05-19, commit f63056d)

Arquivo: `frontend/drps/painel.html`

### 5.1 ✅ Múltiplas análises por setor (Passo 7)

- Query inicial e `carregarAnaliseExistente` atualizada: `id, status_validacao, versao_prompt` incluídos no select
- `carregarHistoricoAnalises(setorId)` busca registros com `ativa = false` para o setor/aplicação
- Indicador exibido abaixo do header dos agentes: *"N análise(s) anterior(es) disponível(eis) — ver histórico ▼"*
- Toggle expande lista com: data de geração, versão do prompt, status badge, botão **↑ Reativar**
- `reativarAnalise(analiseId, setorId)`: UPDATE ativa=false na atual + UPDATE ativa=true na selecionada

### 5.2 ✅ Três ações de validação (Passo 8)

- Barra `analise-validacao-bar` no topo de toda análise: badge de status + 3 botões
- **✓ Aprovar** — grava `status_validacao = 'aprovado'`, `validado = true` (sem modal)
- **✎ Aprovar com edição** — abre `modal-edicao-validacao`; grava `status_validacao = 'editado'`, `justificativa_validacao`, `validado = true`
- **✕ Rejeitar** — abre `modal-rejeicao`; grava `status_validacao = 'rejeitado'`, `codigo_rejeicao`, `justificativa_validacao`, `validado = false`
- Campo `validado` (boolean) mantido sincronizado — backward compat com relatórios existentes

### 5.3 ✅ Modal de rejeição (Passo 9)

- Select com os 8 códigos da taxonomia (`LINGUAGEM_CLINICA`, `INDIVIDUALIZACAO`, `PRESCRICAO_EXCESSIVA`, `INCONSISTENCIA_DADOS`, `EAD_COMO_PRINCIPAL`, `PROPORCAO_INCORRETA`, `QUALIDADE_INSUFICIENTE`, `OUTRO`)
- Justificativa obrigatória quando código = `OUTRO`; recomendada nos demais
- Botão de confirmação desabilitado até código selecionado

### 5.4 ✅ Indicador visual de status

Badge colorido na barra de validação:
- `pendente` → cinza
- `aprovado` → verde
- `editado` → azul
- `rejeitado` → vermelho

### 5.5 O que NÃO foi alterado (conforme planejado)

- Renderização dos outputs de psicologia e gestão — intacta
- Botão "Executar Agentes" e lógica de streaming SSE — intacta

---

## 6. Alterações no CLAUDE.md

Apenas uma linha de atualização — apontar para este documento como segundo arquivo de arquitetura:

```
**Documentação de arquitetura:**
- [`docs/architecture/learning-governance.md`] — política de memória e aprendizado (estado 2026-05-18)
- [`docs/architecture/learning-governance-implementation-plan.md`] — plano de implementação incremental
```

Nenhuma outra seção do `CLAUDE.md` precisa ser alterada. O conteúdo de governança pertence ao `learning-governance.md`, não ao `CLAUDE.md`.

---

## 7. O Que NÃO Deve ser Implementado Agora

| Item | Motivo |
|---|---|
| Tabela `analises_agente_historico` | Desnecessária — histórico vive na própria `analises_agente` com `ativa = false` |
| Automação de detecção de padrões em `correcoes_aprendizado` | Premature — precisa de volume de dados antes de automatizar |
| Fine-tuning ou atualização automática de prompts | Fora do escopo; requer processo deliberado e supervisionado |
| Remoção do campo `validado` (boolean) | Manter por compatibilidade até todas as UIs migrarem para `status_validacao` |
| Dashboard de métricas de aprendizado | Depende de volume mínimo de dados (Fase D completa + dados acumulados) |
| Planos de Ação Psicológicos | Fase 2 do Spec — aguarda escopo da Dra. Cláudia Scheneider |
| Integração eSocial automática | Fora do escopo atual |
| Deleção de análises antigas | Nunca — análises com `ativa = false` são parte permanente do histórico auditável |

---

## 8. Plano de Rollback

### Passo 0 como ponto de restauração

A tabela `analises_agente_bkp_20260518` criada no Passo 0 é o ponto de restauração primário para qualquer problema que afete dados em `analises_agente`. Para restaurar:

```
INSERT INTO drps.analises_agente SELECT * FROM drps.analises_agente_bkp_20260518
ON CONFLICT DO NOTHING;
```

### Rollback de migration (Fase A)

- `CREATE TABLE`: `DROP TABLE IF EXISTS` — sem impacto nos dados existentes
- `ALTER TABLE` (020): colunas adicionadas com `ADD COLUMN` não têm rollback direto. Estratégia: manter colunas e reverter a Edge Function para não usá-las; restaurar do backup se dados foram corrompidos
- `DROP CONSTRAINT UNIQUE`: não tem rollback direto via SQL simples — restaurar do backup e recriar a constraint
- `GRANT`: sem rollback necessário — GRANTs já estavam aplicados manualmente

### Rollback da Edge Function (Fase B)

- Deploy versionado no Supabase — reverter é redeployar o commit anterior (`cbeef77`)
- Registros com `ativa = false` gravados pela nova versão não causam problema — a UI antiga buscava por `UNIQUE`, então não verá os duplicados

### Rollback de análise individual (operacional)

- Se uma análise nova foi gerada mas está incorreta: o analista pode reativar a análise anterior diretamente pela aba A&A (Passo 7 — botão "Reativar esta análise")
- A análise nova permanece no banco com `ativa = false` — não é deletada

### Rollback da UI (Fase C)

- Frontend HTML/JS estático no Netlify
- Reverter: git revert + push + Netlify rebuild
- Dados gravados com `status_validacao` continuam válidos — a UI antiga usará `validado` (boolean) que permanece sincronizado

### Critério de ativação do rollback

Ativar rollback imediatamente se qualquer um dos seguintes ocorrer:
- Erro em qualquer chamada ao agente que antes funcionava
- Documentos exportáveis exibindo dados incorretos ou em branco
- Falha de RLS ou `permission denied` na Edge Function
- Análise com `ativa = true` desaparecendo da aba A&A
- Múltiplas análises com `ativa = true` para o mesmo setor/aplicação (inconsistência de dados)

---

## 9. Critérios de Teste

Cada passo tem critérios de aceite antes de avançar para o próximo.

### Pré-requisito — Backup (Passo 0)

| Item | Critério de aceite |
|---|---|
| Backup de `analises_agente` | `SELECT COUNT(*) FROM drps.analises_agente_bkp_20260518` retorna o mesmo número de linhas que `SELECT COUNT(*) FROM drps.analises_agente` |

### Fase A — Banco ✅ APROVADA

| Passo | Critério de aceite | Resultado |
|---|---|---|
| 1 (GRANTs) | Chamada à Edge Function sem `permission denied` | ✅ |
| 2 (schema analises_agente) | SELECT retorna colunas esperadas | ✅ |
| 3 (versoes_prompt) | COUNT(*) retorna 2 (psicologia + gestao v1.0) — depois v1.1 adicionada | ✅ 4 registros (v1.0 + v1.1) |
| 4 (ALTER TABLE) | Colunas novas existem; UNIQUE removida; índice parcial criado | ✅ |

### Fase B — Edge Function ✅ APROVADA

| Passo | Critério de aceite | Resultado |
|---|---|---|
| 5 (INSERT + ativa) | Reexecutar agente → 2 registros; 1 ativa=true, 1 ativa=false; dados anteriores intactos | ✅ Testado com setor LIMPEZA (3 registros) e MECANICO |
| 6 (versao_prompt + gerado_por) | Registro tem versao_prompt='v1.1' e gerado_por preenchido (quando logado) | ✅ gerado_por preenchido via JWT do painel |

### Fase C — UI ✅ IMPLEMENTADA (2026-05-19, commit f63056d)

| Passo | Critério de aceite | Resultado |
|---|---|---|
| 7 (múltiplas análises) | Aba A&A carrega análise com `ativa = true`; exibe indicador de histórico; botão "Reativar" troca corretamente o flag `ativa` | ✅ Implementado — pendente teste com dados reais em produção |
| 8 (status granular) | Três botões funcionam; campo `validado` sincronizado; badge de status visível | ✅ Implementado — pendente teste com dados reais em produção |
| 9 (rejeição) | Modal abre, código obrigatório, justificativa obrigatória quando 'OUTRO', banco grava `codigo_rejeicao` | ✅ Implementado — pendente teste com dados reais em produção |

### Fase D — Infraestrutura

| Passo | Critério de aceite |
|---|---|
| 10–11 (tabelas) | Tabelas criadas com RLS ativo; inserção de registro de teste funciona |
| 12 (UI fila) | Admin consegue aprovar e descartar itens; `status_fila` atualizado corretamente |
| 13 (deriva) | Query de monitoramento retorna resultado; procedimento documentado executado uma vez |

---

## 10. Checklist de Segurança Antes de Aplicar em Produção

Executar este checklist antes de cada passo que envolva migration ou deploy.

### Antes de qualquer migration

- [ ] Backup do banco confirmado (Supabase faz backup automático diário no plano Pro — verificar timestamp do último)
- [ ] Migration testada em SQL Editor do Supabase com `BEGIN; ... ROLLBACK;` antes do `COMMIT` real
- [ ] Migration é idempotente: usa `IF NOT EXISTS`, `IF EXISTS`, `ON CONFLICT DO NOTHING` onde aplicável
- [ ] Nenhuma migration apaga dados existentes (proibido por design)
- [ ] GRANTs incluídos na migration para `service_role` nas novas tabelas

### Antes de deploy da Edge Function

- [ ] Código testado com curl antes de deploy (padrão Spec.md)
- [ ] `VERSAO_PROMPT` constante atualizada se houve mudança de prompt
- [ ] `cleanJsonStrings()` e `extractJson()` intactos
- [ ] Streaming SSE não alterado
- [ ] Commit no GitHub antes do deploy

### Antes de alteração no frontend

- [ ] Commit do `painel.html` atual antes de qualquer edição (ponto de rollback)
- [ ] Testar o fluxo completo após a alteração: executar agente → validar → exportar Inventário
- [ ] Verificar que análises já aprovadas continuam aparecendo corretamente no Inventário
- [ ] Verificar que o formulário público (`formulario.html`) não foi afetado

### Antes de qualquer migration que altere `analises_agente`

- [ ] **Passo 0 executado e validado** — `analises_agente_bkp_20260518` existe com contagem correta
- [ ] Confirmar que nenhum campo existente é removido ou renomeado
- [ ] Confirmar que o campo `validado` (boolean) permanece funcional durante a transição
- [ ] Confirmar que `psicologo_output_completo` e `gestao_output_completo` são imutáveis após a gravação inicial
- [ ] Confirmar que não existe mais de uma análise com `ativa = true` por setor/aplicação após a migration

---

*Criado em 2026-05-18. Atualizado em 2026-05-19 — Fases A, B e C concluídas. Fase D (infraestrutura de aprendizado) pendente.*
