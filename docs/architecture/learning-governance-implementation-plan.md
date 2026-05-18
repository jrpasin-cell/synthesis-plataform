# Plano de Implementação — Governança de Memória dos Agentes

**Documento:** `docs/architecture/learning-governance-implementation-plan.md`
**Base:** `docs/architecture/learning-governance.md`
**Criado em:** 2026-05-18
**Atualizado em:** 2026-05-18 — decisões arquiteturais incorporadas
**Estado de partida:** Fase 1 concluída — agentes funcionando, validação por boolean, sem versionamento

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
  Passo 0: Backup — clonar drps.analises_agente para tabela de segurança

FASE A — Banco
  Passo 1: Migration — GRANTs service_role formalizados
  Passo 2: Migration — documentar estado atual de analises_agente (CREATE IF NOT EXISTS)
  Passo 3: Migration — tabela drps.versoes_prompt + seed v1.0
  Passo 4: Migration — ALTER TABLE analises_agente:
             • Adicionar: ativa (boolean), gerada_por, versao_prompt,
               status_validacao, codigo_rejeicao, output_*_validado,
               validada_por, validada_em, justificativa_validacao
             • Remover: constraint UNIQUE (aplicacao_id, setor_id)
             • Setar: ativa = true em todos os registros existentes
  [NOTA: analises_agente_historico NÃO é necessário — histórico vive na própria tabela]

FASE B — Edge Function (sem impacto na UI)
  Passo 5: Substituir upsert por INSERT + setar ativa = false nos anteriores
  Passo 6: Gravar versao_prompt + gerada_por em cada análise

FASE C — UI de validação granular (aba Análise e Avaliação)
  Passo 7: Adaptar aba A&A para múltiplas análises por setor (exibir ativa, listar histórico)
  Passo 8: Substituir boolean validado por status granular (aprovado/editado/rejeitado)
  Passo 9: Adicionar códigos de rejeição + justificativa obrigatória

FASE D — Infraestrutura de aprendizado (futuro)
  Passo 10: Migration — drps.validacoes_agente (log append-only de validações)
  Passo 11: Migration — drps.correcoes_aprendizado (fila de candidatos a aprendizado)
  Passo 12: UI de revisão da fila (painel admin)
  Passo 13: Protocolo de detecção de deriva (queries + procedimento trimestral)
```

**Regra de sequenciamento:** banco primeiro, Edge Function segundo, UI terceiro. Nunca ao contrário.

---

## 3. Migrations Necessárias

Seis migrations novas, em ordem de execução. **Passo 0 (backup) precede todas.**

| # | Migration | Tipo | O que faz | Risco |
|---|---|---|---|---|
| — | **Passo 0 — backup** | SQL manual | Clonar `analises_agente` → `analises_agente_bkp_20260518` | Zero |
| 017 | `017_grants_service_role.sql` | GRANT | Formaliza os GRANTs já aplicados manualmente | Zero — já estão no banco |
| 018 | `018_analises_agente_schema.sql` | CREATE TABLE | Documenta estado atual da tabela (`CREATE IF NOT EXISTS`) | Baixo |
| 019 | `019_versoes_prompt.sql` | CREATE TABLE | Cria `drps.versoes_prompt` + seed v1.0 psicologia e gestão | Zero |
| 020 | `020_analises_agente_governanca.sql` | ALTER TABLE | Adiciona: `ativa` (bool, default true), `gerada_por`, `versao_prompt`, `status_validacao`, `codigo_rejeicao`, `output_*_validado`, `validada_por`, `validada_em`, `justificativa_validacao` — Remove: `UNIQUE (aplicacao_id, setor_id)` — Seta: `ativa = true` em todos os registros existentes | Médio — ALTER TABLE + DROP CONSTRAINT |
| 021 | `021_validacoes_agente.sql` | CREATE TABLE | Log append-only de validações humanas | Zero |
| 022 | `022_correcoes_aprendizado.sql` | CREATE TABLE | Fila de correções candidatas a aprendizado | Zero |

**`analises_agente_historico` não é necessária** — o histórico de análises vive na própria `analises_agente` com `ativa = false`. Registros anteriores são preservados e acessíveis.

**Nota sobre migration 018:** em produção, a tabela já existe. `CREATE TABLE IF NOT EXISTS` garante idempotência. Em ambiente novo, cria a tabela do zero.

**Nota sobre migration 020:** a remoção de `UNIQUE (aplicacao_id, setor_id)` é a alteração mais sensível. Sem a constraint, múltiplos registros por setor/aplicação são permitidos — comportamento correto e intencional. A Edge Function passa a usar INSERT + controle de `ativa` em vez de upsert.

---

## 4. Alterações na Edge Function

Arquivo: `supabase/functions/agente-psicossocial/index.ts`

**Dependência de todas as alterações:** migration 020 executada e validada.

### 4.1 Substituir upsert por INSERT + controle de `ativa`

Lógica nova em dois passos (substitui o upsert atual):

1. Setar `ativa = false` em todos os registros existentes para `aplicacao_id + setor_id`
2. Fazer INSERT do novo registro com `ativa = true`, `validado = false`, `status_validacao = 'pendente'`

O resultado: nova análise fica ativa; análises anteriores ficam preservadas com `ativa = false` na mesma tabela.

### 4.2 Gravar `versao_prompt` e `gerada_por`

- Adicionar constante `VERSAO_PROMPT = 'v1.0'` no topo do arquivo
- Extrair `user_id` do JWT da requisição antes de processar
- Incluir ambos os campos no INSERT

### 4.3 O que NÃO alterar na Edge Function agora

- Prompts dos agentes — sem mudança de conteúdo neste plano
- Estrutura do JSON de output — nenhuma alteração de schema
- Lógica de streaming SSE — funcionando, não tocar
- `cleanJsonStrings()` e `extractJson()` — não remover

---

## 5. Alterações na Aba Análise e Avaliação

Arquivo: `frontend/drps/painel.html`

**Dependência:** migration 020 executada + Fase B da Edge Function concluída.

### 5.1 Adaptar para múltiplas análises por setor (Passo 7)

Com o campo `ativa`, a aba A&A precisa carregar a análise correta e permitir navegar no histórico:

- Query de carregamento: `WHERE aplicacao_id = X AND setor_id = Y AND ativa = true`
- Exibir indicador de que existem análises anteriores (se `COUNT(*) WHERE ativa = false > 0`)
- Permitir visualizar análise anterior (read-only) sem reativá-la automaticamente
- Botão "Reativar esta análise" — seta `ativa = false` na análise atual, `ativa = true` na selecionada

### 5.2 Substituir botão "Aprovar" por três ações (Passo 8)

O botão atual grava `validado = true`. Substituir por:

- **Aprovar** — grava `status_validacao = 'aprovado'`, `validada_por`, `validada_em`
- **Aprovar com edição** — abre modal; grava `status_validacao = 'editado'`, `output_*_validado`, `justificativa_validacao`, `validada_por`, `validada_em`
- **Rejeitar** — abre modal; grava `status_validacao = 'rejeitado'`, `codigo_rejeicao`, `justificativa_validacao`, `validada_por`, `validada_em`

**Compatibilidade retroativa:** manter `validado = true` sincronizado quando `status_validacao IN ('aprovado', 'editado')`.

### 5.3 Modal de rejeição (Passo 9)

Campos obrigatórios:
- Select com os 8 códigos de rejeição (taxonomia documentada na seção 7 do `learning-governance.md`)
- Textarea de justificativa — obrigatória quando código = `OUTRO`, recomendada nos demais
- Botão de confirmação desabilitado até código selecionado

### 5.4 Indicador visual de status

Exibir `status_validacao` por setor na aba A&A:
- `pendente` → cinza
- `aprovado` → verde
- `editado` → azul
- `rejeitado` → vermelho

### 5.5 O que NÃO alterar na aba A&A agora

- Renderização dos outputs de psicologia e gestão
- Botão "Executar Agentes" e lógica de streaming SSE no frontend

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

### Fase A — Banco

| Passo | Critério de aceite |
|---|---|
| 1 (GRANTs) | Chamada à Edge Function via curl sem `permission denied` |
| 2 (schema analises_agente) | `SELECT *` na tabela retorna as colunas esperadas em ambiente de homologação |
| 3 (versoes_prompt) | `SELECT COUNT(*) FROM drps.versoes_prompt` retorna 2 (psicologia + gestao v1.0) |
| 4 (ALTER TABLE) | Colunas novas existem; `SELECT ativa, COUNT(*) GROUP BY 1` retorna apenas `true`; `SELECT status_validacao, COUNT(*) GROUP BY 1` retorna 'aprovado' e 'pendente'; constraint UNIQUE removida |

### Fase B — Edge Function

| Passo | Critério de aceite |
|---|---|
| 5 (INSERT + ativa) | Reexecutar agente para setor já analisado → 2 registros na tabela; 1 com `ativa = true`, 1 com `ativa = false`; nenhum dado anterior perdido |
| 6 (versao_prompt + gerada_por) | Registro novo tem `versao_prompt = 'v1.0'` e `gerada_por` preenchido |

### Fase C — UI

| Passo | Critério de aceite |
|---|---|
| 7 (múltiplas análises) | Aba A&A carrega análise com `ativa = true`; exibe indicador de histórico; botão "Reativar" troca corretamente o flag `ativa` |
| 8 (status granular) | Três botões funcionam; Inventário só exibe análises com `ativa = true` E `status_validacao IN ('aprovado', 'editado')` |
| 9 (rejeição) | Modal abre, código obrigatório, justificativa obrigatória quando 'OUTRO', banco grava `codigo_rejeicao` |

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
- [ ] Confirmar que `output_psicologia` e `output_gestao` são imutáveis após a gravação inicial
- [ ] Confirmar que não existe mais de uma análise com `ativa = true` por setor/aplicação após a migration

---

*Criado em 2026-05-18. Atualizado em 2026-05-18 com decisões arquiteturais. Atualizar status de cada passo conforme a implementação avança.*
