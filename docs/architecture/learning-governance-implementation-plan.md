# Plano de Implementação — Governança de Memória dos Agentes

**Documento:** `docs/architecture/learning-governance-implementation-plan.md`
**Base:** `docs/architecture/learning-governance.md`
**Criado em:** 2026-05-18
**Estado de partida:** Fase 1 concluída — agentes funcionando, validação por boolean, sem versionamento

---

## Objetivo

Transformar a governança de memória definida em `learning-governance.md` em etapas executáveis, sem quebrar o fluxo atual de coleta, análise e exportação de documentos.

---

## 1. Riscos Atuais que Precisam ser Corrigidos Primeiro

Estes riscos existem **hoje** e precisam ser resolvidos antes de qualquer nova funcionalidade de aprendizado.

### Risco 1 — Output original sobrescrito ao reexecutar (ALTO)

**Situação:** o upsert `onConflict: 'aplicacao_id,setor_id'` na Edge Function substitui `output_psicologia` e `output_gestao` ao rodar novamente para o mesmo setor. O output anterior se perde sem rastro.

**Impacto:** viola o princípio de imutabilidade documentado na seção 5 do `learning-governance.md`. Qualquer análise já aprovada pode ser destruída por uma reexecução acidental.

**Correção necessária:** gravar o output anterior em tabela histórico antes de sobrescrever. Requer migration + alteração na Edge Function.

**Prioridade:** corrigir antes de qualquer outro passo.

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
FASE A — Correção de riscos (banco)
  Passo 1: Migration — GRANTs service_role formalizados
  Passo 2: Migration — documentar estado atual de analises_agente (sem alterar produção)
  Passo 3: Migration — tabela drps.versoes_prompt
  Passo 4: Migration — campos de governança em analises_agente (ALTER TABLE)
  Passo 5: Migration — tabela drps.analises_agente_historico

FASE B — Edge Function (sem impacto na UI)
  Passo 6: Gravar versao_prompt + gerada_por em cada análise
  Passo 7: Corrigir upsert — salvar output anterior no histórico antes de sobrescrever

FASE C — UI de validação granular (aba Análise e Avaliação)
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

Seis migrations novas, em ordem de execução:

| # | Migration | Tipo | O que faz | Risco |
|---|---|---|---|---|
| 017 | `017_grants_service_role.sql` | GRANT | Formaliza os GRANTs já aplicados manualmente | Zero — já estão no banco |
| 018 | `018_analises_agente_schema.sql` | CREATE TABLE | Documenta o estado atual da tabela (não executa em produção onde já existe) | Baixo |
| 019 | `019_versoes_prompt.sql` | CREATE TABLE | Cria `drps.versoes_prompt` + seed com v1.0 dos dois agentes | Zero |
| 020 | `020_analises_agente_governanca.sql` | ALTER TABLE | Adiciona campos: `gerada_por`, `versao_prompt`, `status_validacao`, `codigo_rejeicao`, `output_*_validado`, `validada_por`, `validada_em`, `justificativa_validacao` | Baixo — ADD COLUMN com DEFAULT |
| 021 | `021_analises_agente_historico.sql` | CREATE TABLE | Cria tabela de histórico de reexecuções | Zero |
| 022 | `022_validacoes_agente.sql` | CREATE TABLE | Log append-only de validações humanas | Zero |
| 023 | `023_correcoes_aprendizado.sql` | CREATE TABLE | Fila de correções candidatas a aprendizado | Zero |

**Nota sobre migration 018:** em produção, a tabela já existe. A migration deve incluir `CREATE TABLE IF NOT EXISTS` e ser idempotente. Em ambiente novo (homologação, restauração), ela criará a tabela corretamente.

**Nota sobre migration 020:** o ALTER TABLE adiciona campos com `DEFAULT` — não trava a tabela e não impacta queries existentes. Após executar, rodar UPDATE para sincronizar `status_validacao` com o valor atual de `validado`.

---

## 4. Alterações na Edge Function

Arquivo: `supabase/functions/agente-psicossocial/index.ts`

### 4.1 Gravar `versao_prompt` e `gerada_por`

- Adicionar constante `VERSAO_PROMPT = 'v1.0'` no topo do arquivo
- Extrair `user_id` do JWT da requisição antes de processar
- Incluir ambos os campos no objeto do upsert

**Dependência:** migration 020 executada e validada.

### 4.2 Corrigir upsert — preservar output original

Lógica a inserir antes do upsert atual:

1. Consultar `analises_agente` para verificar se já existe registro para `aplicacao_id + setor_id`
2. Se existir: inserir o output atual (antes de ser sobrescrito) em `analises_agente_historico`
3. O upsert segue normalmente — mas o histórico foi preservado

**Dependência:** migration 021 executada e validada.

### 4.3 Gravar `status_validacao = 'pendente'` no upsert

Substituir a gravação de `validado: false` por `status_validacao: 'pendente'` (mantendo `validado: false` por compatibilidade durante a transição).

**Dependência:** migration 020 executada.

### 4.4 O que NÃO alterar na Edge Function agora

- Prompts dos agentes — sem mudança de conteúdo neste plano
- Estrutura do JSON de output — nenhuma alteração de schema
- Lógica de streaming SSE — funcionando, não tocar
- `cleanJsonStrings()` e `extractJson()` — não remover

---

## 5. Alterações na Aba Análise e Avaliação

Arquivo: `frontend/drps/painel.html`

### 5.1 Substituir botão "Aprovar" por três ações

O botão atual grava `validado = true`. Substituir por:

- **Aprovar** — grava `status_validacao = 'aprovado'`, `validada_por`, `validada_em`
- **Aprovar com edição** — abre modal de edição do texto; grava `status_validacao = 'editado'`, `output_*_validado`, `justificativa_validacao`, `validada_por`, `validada_em`
- **Rejeitar** — abre modal de rejeição; grava `status_validacao = 'rejeitado'`, `codigo_rejeicao`, `justificativa_validacao`, `validada_por`, `validada_em`

**Compatibilidade retroativa:** manter `validado = true` sincronizado quando `status_validacao IN ('aprovado', 'editado')`.

### 5.2 Modal de rejeição

Campos obrigatórios:
- Select com os 8 códigos de rejeição (taxonomia documentada na seção 7 do `learning-governance.md`)
- Textarea de justificativa — obrigatória quando código = `OUTRO`, recomendada nos demais
- Botão de confirmação desabilitado até código selecionado

### 5.3 Indicador visual de status

Exibir o `status_validacao` de forma visível por setor na aba A&A:
- `pendente` → cinza
- `aprovado` → verde
- `editado` → azul
- `rejeitado` → vermelho

### 5.4 O que NÃO alterar na aba A&A agora

- Lógica de carregamento da análise existente do banco
- Renderização dos outputs de psicologia e gestão
- Botão "Executar Agentes" — sem mudança
- Lógica de streaming SSE no frontend

**Dependência:** migration 020 executada + Fase B da Edge Function concluída.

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
| Automação de detecção de padrões em `correcoes_aprendizado` | Premature — precisa de volume de dados antes de automatizar |
| Fine-tuning ou atualização automática de prompts | Fora do escopo desta fase; requer processo deliberado e supervisionado |
| Remoção do campo `validado` (boolean) | Manter por compatibilidade até todas as UIs migrarem para `status_validacao` |
| Histórico retroativo em `analises_agente_historico` | Não é possível reconstituir outputs anteriores que já foram sobrescritos |
| Dashboard de métricas de aprendizado | Depende de volume mínimo de dados (Fase D completa + dados acumulados) |
| Planos de Ação Psicológicos | Fase 2 do Spec — aguarda escopo da Dra. Cláudia Scheneider |
| Integração eSocial automática | Fora do escopo atual |

---

## 8. Plano de Rollback

Cada passo tem uma estratégia de rollback independente.

### Rollback de migration (qualquer passo da Fase A)

- Migrations de `CREATE TABLE`: `DROP TABLE IF EXISTS` — sem impacto nos dados existentes
- Migration de `ALTER TABLE` (020): colunas adicionadas com `ADD COLUMN` não têm rollback direto sem perda de dados. Estratégia: manter as colunas e reverter a Edge Function para não gravá-las
- Migration de `GRANT`: não tem rollback necessário — GRANTs já estavam aplicados manualmente

### Rollback da Edge Function (Fase B)

- A Edge Function tem deploy versionado no Supabase
- Para reverter: redeployar o commit anterior (`cbeef77`)
- Os dados já gravados com os novos campos não são afetados — os campos têm DEFAULT e aceitam nulo

### Rollback da UI (Fase C)

- O frontend é HTML/JS estático no Netlify
- Reverter: republicar a versão anterior do `painel.html` via git revert + push + Netlify rebuild
- Os dados gravados com `status_validacao` continuam válidos — a UI apenas não os exibe

### Critério de ativação do rollback

Ativar rollback imediatamente se qualquer um dos seguintes ocorrer após um deploy:
- Erro em qualquer chamada ao agente que antes funcionava
- Documentos exportáveis exibindo dados incorretos ou em branco
- Falha de RLS ou `permission denied` na Edge Function
- Análise aprovada desaparecendo da aba A&A

---

## 9. Critérios de Teste

Cada passo tem critérios de aceite antes de avançar para o próximo.

### Fase A — Banco

| Passo | Critério de aceite |
|---|---|
| 1 (GRANTs) | Chamada à Edge Function via curl sem `permission denied` |
| 2 (schema analises_agente) | `SELECT *` na tabela retorna as colunas esperadas em ambiente de homologação |
| 3 (versoes_prompt) | `SELECT COUNT(*) FROM drps.versoes_prompt` retorna 2 (psicologia + gestao v1.0) |
| 4 (ALTER TABLE) | Todas as colunas novas existem; `SELECT status_validacao, COUNT(*) GROUP BY 1` retorna apenas 'aprovado' e 'pendente' |
| 5 (historico) | Tabela criada; `SELECT COUNT(*) FROM drps.analises_agente_historico` retorna 0 |

### Fase B — Edge Function

| Passo | Critério de aceite |
|---|---|
| 6 (versao_prompt + gerada_por) | Após análise de um setor: `versao_prompt = 'v1.0'` e `gerada_por` preenchido |
| 7 (histórico) | Reexecutar agente para setor já analisado → `analises_agente_historico` tem 1 novo registro com output anterior |

### Fase C — UI

| Passo | Critério de aceite |
|---|---|
| 8 (status granular) | Os três botões funcionam; banco grava campos corretos; Inventário só exibe análises com status 'aprovado' ou 'editado' |
| 9 (rejeição) | Modal abre, código é obrigatório, justificativa obrigatória quando 'OUTRO', banco grava `codigo_rejeicao` |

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

### Antes de qualquer alteração que toque `analises_agente`

- [ ] Confirmar que nenhum campo existente é removido ou renomeado
- [ ] Confirmar que o campo `validado` (boolean) permanece funcional durante a transição
- [ ] Confirmar que `output_psicologia` e `output_gestao` são somente leitura após a gravação inicial

---

*Criado em 2026-05-18. Este plano deve ser atualizado conforme cada passo for concluído.*
