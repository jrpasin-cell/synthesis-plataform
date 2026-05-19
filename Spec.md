# Spec — SYNTHESIS Platform
**Fase 1 — Conclusão do fluxo básico dos Agentes de IA** ✅ CONCLUÍDA
Versão 1.1 — Maio 2026

---

## Status de Implementação — Fase 1

| Passo | Item | Commit | Status |
|---|---|---|---|
| 1 | Migrations 015 e 016 | — (executadas no Supabase) | ✅ |
| 2 | UI Indicadores SO — aba Qualitativa | ce2333b | ✅ |
| 3 | Edge Function `agente-psicossocial` | 7190aa5 | ✅ |
| 4 | Aba Análise e Avaliação — integração IA | 798725f | ✅ |
| 5 | Inventário — coluna Indicadores SO | a210c27 | ✅ |

**Fase 1 concluída em Maio 2026.**
Próxima fase: Planos de Ação Psicológicos — aguardando escopo da Dra. Cláudia Scheneider.

---

## Log de Deploy e Testes — 16 Mai 2026

### Deploy da Edge Function

**Tentativa 1 — falha de sintaxe no comando:**
```
npx supabase functions deploy agente-psicossocial --fmlsvuxvicqvqyeedoth --access-tokens ...
```
Erro: flags `--project-ref` e `--access-token` usadas incorretamente.

**Tentativa 2 — flag `--access-token` não reconhecida:**
A versão do CLI instalada via npx não suporta `--access-token` como flag. Solução: usar a variável de ambiente `SUPABASE_ACCESS_TOKEN`.

**Tentativa 3 — prefixo do token errado:**
Token enviado com prefixo `bp_` em vez de `sbp_`. CLI retornou "Invalid access token format".

**Deploy bem-sucedido:**
```bash
SUPABASE_ACCESS_TOKEN=sbp_... npx supabase functions deploy agente-psicossocial \
  --project-ref fmlsvuxvicqvqyeedoth --no-verify-jwt --use-api
```
Confirmação: `Deployed Functions on project fmlsvuxvicqvqyeedoth: agente-psicossocial`

---

### Testes da Edge Function

**Teste 1 — Erro: `permission denied for schema drps`**
- Causa: a Edge Function usa `SUPABASE_SERVICE_ROLE_KEY` internamente via `createClient`, mas o role `service_role` não tinha `GRANT USAGE` nos schemas `drps` e `core` (migrations concederam apenas a `authenticated` e `anon`).
- Correção aplicada via SQL (Management API):
  ```sql
  GRANT USAGE ON SCHEMA drps TO service_role;
  GRANT USAGE ON SCHEMA core TO service_role;
  GRANT ALL ON ALL TABLES IN SCHEMA drps TO service_role;
  GRANT ALL ON ALL TABLES IN SCHEMA core TO service_role;
  GRANT ALL ON ALL SEQUENCES IN SCHEMA drps TO service_role;
  ```
- **Nota:** adicionar esses GRANTs a uma migration futura para garantir reprodutibilidade.

**Teste 2 — Erro: `column empresas.segmento_outro does not exist`**
- Causa: o arquivo `001_schema_inicial.sql` foi atualizado localmente com a coluna `segmento_outro`, mas a migration nunca foi aplicada ao banco de produção. A tabela real em produção não tem essa coluna.
- Colunas reais confirmadas no banco:
  `id, razao_social, cnpj_digits, cnpj_formatado, endereco, celular, segmento, formato_contrato, status, slug, criada_em, atualizada_em, criada_por, tem_rh_estruturado, tem_lideranca_intermediaria, tem_cipa_ativa, porte_empresa, regime_predominante`
- Correção: Edge Function atualizada para selecionar `porte_empresa, regime_predominante` em vez de `segmento_outro`. Commit `f825e8e`. Redeploy realizado.

**Teste 3 — Erro: `Anthropic API 500: Internal server error`**
- Causa: **incidente ativo na Anthropic** em 16/05/2026 a partir das 18h08 UTC.
  - Status: `Elevated error rates on requests to multiple models`
  - Componentes afetados: claude.ai, Console, API (api.anthropic.com), Claude Code — todos com Partial Outage.
  - Referência: https://status.claude.com
- Erro externo — código da função está correto.

**Testes 4 e 5 — Timeout (`Exit code 28` / curl `--max-time 120`)**
- Após normalização da Anthropic (status voltou a "All Systems Operational"), os testes continuaram falhando por timeout.
- Com `--max-time 180` e flag `-v`, o erro real foi revelado:

**Teste 6 — Erro: `WORKER_RESOURCE_LIMIT`**
- Resposta HTTP com header `sb-error-code: WORKER_RESOURCE_LIMIT`
- Mensagem: `Function failed due to not having enough compute resources`
- Tempo total da requisição: **2min30s exatos (150s)**
- Causa raiz: **limite de wall-clock do plano gratuito do Supabase = 150 segundos**
- A chamada ao Claude API (`claude-sonnet-4-5` com `max_tokens: 8192`) para gerar análise completa de 13 tópicos com 9 frameworks leva mais de 150s.
- O código da função, o deploy e a API da Anthropic estão todos corretos — é um limite de infraestrutura.

---

### Diagnóstico e Solução Necessária

O problema é o **plano gratuito do Supabase** (Free tier), que impõe:
- Wall-clock limit: **150 segundos** por invocação
- CPU time limit: 60 segundos

A análise psicossocial completa (13 tópicos, 9 frameworks, JSON estruturado) requer mais tempo de resposta do modelo.

**Opções para resolver (em ordem de preferência):**

| Opção | Impacto | Complexidade |
|---|---|---|
| **A — Upgrade Supabase para Pro** | Wall-clock sobe para 400s — resolve sem alterar código | Nenhuma — só billing |
| **B — Trocar para `claude-haiku-4-5`** | Resposta 5-10x mais rápida, mas análise menos profunda | Alterar 1 linha no `index.ts` |
| **C — Reduzir `max_tokens` para 3000** | Respostas mais curtas, pode truncar análises longas | Alterar 1 linha no `index.ts` |
| **D — Dividir em chamadas menores** | Chamar a função por grupo de tópicos (T01-T06 / T07-T13) | Refatoração média |

**Recomendação:** Opção A (upgrade Supabase Pro) para não sacrificar qualidade da análise da Dra. Cláudia. Se preferir manter plano gratuito, Opção B (haiku) com Opção C combinadas como interim.

---

### Estado atual da Edge Function (16 Mai 2026)

| Item | Status |
|---|---|
| Código no GitHub | ✅ `f825e8e` |
| Deploy no Supabase | ✅ Deployada |
| GRANTs service_role | ✅ Aplicados no banco |
| ANTHROPIC_API_KEY (secret) | ✅ Configurado |
| Teste end-to-end | ❌ Bloqueado por WORKER_RESOURCE_LIMIT (plano gratuito Supabase) |
| **Próxima ação** | ~~Decidir entre Opção A (upgrade) ou B/C (otimizar código)~~ |

---

### Resolução final — 17 Mai 2026

**Ação tomada:** Upgrade para Supabase Pro + streaming SSE end-to-end.

| Problema | Solução aplicada | Commit |
|---|---|---|
| `WORKER_RESOURCE_LIMIT` (plano gratuito) | Upgrade Supabase para Pro (400s wall-clock) | — |
| `IDLE_TIMEOUT` (150s sem dados no Pro) | Edge Function retorna `text/event-stream` imediatamente; envia pings a cada chunk da Anthropic | `e18e27c` |
| Frontend usava `sb.functions.invoke()` (não suporta SSE) | Substituído por `fetch` + `ReadableStream` que consome eventos `ping/status/result/error` | `e18e27c` |

**Teste end-to-end aprovado (CLI):** setor MECANICO, modo `psicologia`, tempo total **2min25s**, análise completa com 9 tópicos, 9 frameworks, alertas críticos e conclusão técnica para AEP. JSON salvo em `drps.analises_agente`. ✅

**Teste 7 — Bug crítico: painel travado em "Verificando sessão"**
- Causa: `} // fim _removidoPlanos` — brace de fechamento sem abertura correspondente na linha 2094 do `painel.html`, resquício de refatoração anterior. Causava `SyntaxError` ao carregar o script, impedindo qualquer execução JS.
- Detectado por: `node --check` extraindo o bloco `<script>` do HTML.
- Correção: remoção da linha. Commit `721b409`.
- Resultado: painel volta a carregar normalmente.

**Teste 8 — Erro no painel: "Agente não retornou JSON válido"**
- Contexto: painel carregou corretamente após fix da brace. Ao clicar "Executar Agentes", o streaming funcionou (pings chegando), mas ao final retornou erro de parse.
- Causa raiz: Claude retorna o JSON dentro de bloco markdown ` ```json ``` ` e insere **quebras de linha literais** dentro de valores string durante o streaming, invalidando o JSON.
- Correções aplicadas (commit `cbeef77`):
  1. **`cleanJsonStrings()`** — varre o candidato JSON antes do `JSON.parse`, converte `\n`/`\r`/`\t` literais dentro de strings em `\\n`/`\\r`/`\\t`
  2. **Instrução no prompt** — adicionado em ambos os agentes: `JSON CRÍTICO: todas as strings em UMA ÚNICA LINHA — nunca use quebra de linha literal dentro de valores string`
- **Status: correções deployadas, aguardando validação no painel.**

---

## ✅ ESTADO ATUAL — 2026-05-19

**Fase 1 validada em produção. Governança de análises (Fase A + B) implementada.**

### Commits da Fase 1 (16-17/Mai/2026)

| Commit | O que foi |
|---|---|
| `f825e8e` | Fix coluna segmento_outro inexistente |
| `e18e27c` | Streaming SSE end-to-end (Edge Function + frontend) |
| `721b409` | Fix brace solta que travava o painel |
| `b947bdc` | Extrator JSON com balanceamento de chaves |
| `cbeef77` | Fix JSON: cleanJsonStrings + instrução no prompt |

### Commits da Governança de Análises (18-19/Mai/2026)

| Commit | O que foi |
|---|---|
| `90747a0` | Fase A — migrations 017-020 (banco) |
| `779d414` | Fase B — substituir upsert por INSERT + controle de ativa |
| `7c4ef0c` | Fix frontend: queries com nomes reais de campo + ativa=true |
| `4dd3cc9` | max_tokens 32000 + beta output-128k |
| `7884198` | max_tokens reduzido para 16000 (evitar timeout 400s) |
| `e758687` | Prompts v1.1 — filtro Médio/Alto/Crítico + concisão |

### Estado atual da infraestrutura

| Item | Status | Commit |
|---|---|---|
| Código no GitHub | ✅ | `e758687` |
| Deploy no Supabase Pro | ✅ versão 16 | `e758687` |
| GRANTs service_role | ✅ migration 017 | `90747a0` |
| ANTHROPIC_API_KEY | ✅ | — |
| Streaming SSE | ✅ | `e18e27c` |
| Persistência INSERT + ativa | ✅ | `779d414` |
| Histórico de análises preservado | ✅ ativa=false | `779d414` |
| Rastreabilidade gerado_por | ✅ extraído do JWT | `779d414` |
| Versionamento de prompts | ✅ v1.1 ativa | `e758687` |
| Frontend queries corrigidas | ✅ | `7c4ef0c` |
| **Próxima fase** | Fase C — UI validação granular | — |

---

## Contexto Original

O PRD define o fluxo completo da plataforma. Esta spec cobriu os 4 itens de alta prioridade que bloqueavam o fluxo operacional dos agentes de IA:

1. **Indicadores de Saúde Ocupacional** — UI na aba Qualitativa (5 blocos eSocial) ✅
2. **Edge Function `agente-psicossocial`** — código dos 2 agentes de IA ✅
3. **Aba Análise e Avaliação** — integração com os agentes + validação ✅
4. **Inventário** — nova coluna Indicadores de Saúde Ocupacional ✅

---

## 1. Indicadores de Saúde Ocupacional (aba Qualitativa)

### 1.1 O que modificar

**Arquivo:** `frontend/drps/painel.html`

### 1.2 Onde inserir

Na função `renderAvaliacao()`, após o bloco de avaliação de probabilidade por tópico (antes do fechamento da seção), adicionar a seção de indicadores por setor.

### 1.3 Estrutura da UI

```
Seção: Indicadores de Saúde Ocupacional
  [Bloco 1 — Afastamentos previdenciários]
    Quantidade (number)
    CID-10 (text — ex: F32, F41, Z73)
    Registro S-2210? (checkbox sim/não)
    Observação (textarea)

  [Bloco 2 — Atestados médicos recorrentes]
    CID predominante (text)
    Padrão (select: individual / grupo / setorial)
    Quantidade (number)
    Observação (textarea)

  [Bloco 3 — CAT — Comunicação de Acidente de Trabalho]
    Quantidade (number)
    Natureza (select: acidente físico / doença ocupacional / transtorno mental)
    S-2210 enviado? (checkbox sim/não)
    Observação (textarea)

  [Bloco 4 — Monitoramento biológico / PCMSO]
    PCMSO atualizado? (checkbox sim/não)
    S-2220 enviado? (checkbox sim/não)
    Observação (textarea)

  [Bloco 5 — Coerência com S-2240]
    Coerente com S-2240? (checkbox sim/não)
    Divergências (textarea — visível apenas se "não")
    Observação (textarea)

  [Observação geral do avaliador] (textarea)

  [Botão: Salvar indicadores]
```

### 1.4 Lógica de persistência

```javascript
// Carregamento — adicionar ao carregarPainel():
sb.schema('drps').from('indicadores_saude_ocupacional')
  .select('*').eq('aplicacao_id', aplicacaoId)
// Resultado: indicadoresMap[setorId] → row completo

// Salvamento — função salvarIndicadores(setorId):
await sb.schema('drps').from('indicadores_saude_ocupacional')
  .upsert({
    aplicacao_id: aplicacaoAtual.id,
    setor_id: setorId,
    b1_quantidade, b1_cid10, b1_registro_s2210, b1_observacao,
    b2_cid_predominante, b2_padrao, b2_quantidade, b2_observacao,
    b3_quantidade, b3_natureza, b3_s2210_enviado, b3_observacao,
    b4_pcmso_atualizado, b4_s2220_enviado, b4_observacao,
    b5_coerente_s2240, b5_divergencias, b5_observacao,
    observacao_avaliador,
    atualizada_por: usuarioAtual.id
  }, { onConflict: 'aplicacao_id,setor_id' })
```

### 1.5 Variável de estado a criar

```javascript
let indicadoresMap = {}; // setorId → row de drps.indicadores_saude_ocupacional
```

---

## 2. Edge Function `agente-psicossocial`

### 2.1 Arquivo a criar

**Arquivo:** `supabase/functions/agente-psicossocial/index.ts`

### 2.2 Input esperado (POST body)

```typescript
interface InputAgente {
  aplicacao_id: string;
  setor_id: string;      // analisa um setor por chamada
  modo: 'psicologia' | 'gestao' | 'ambos';  // qual agente executar
}
```

### 2.3 Dados que a Edge Function deve buscar do banco

```typescript
// 1. Contexto da empresa
const empresa = await supabase.from('core.empresas')
  .select('razao_social, segmento, total_colaboradores, ...')

// 2. Escores DRPS por tópico (calculados na edge — não em client)
const respostas = await supabase.schema('drps').from('respostas')
  .select('respostas, setor_id').eq('aplicacao_id', aplicacao_id)
  .eq('setor_id', setor_id)

const questoes = await supabase.schema('drps').from('questoes')
  .select('id, codigo, topico_id, logica').eq('versao_instrumento', 1)

// Calcular escores: média por tópico (0-4, com correção invertida)

// 3. Avaliação qualitativa da psicóloga por tópico
const avaliacoes = await supabase.schema('drps').from('avaliacoes_probabilidade')
  .select('topico_id, classificacao, justificativa, respostas_criterios')
  .eq('aplicacao_id', aplicacao_id).eq('setor_id', setor_id)

// 4. Indicadores de Saúde Ocupacional do setor
const indicadores = await supabase.schema('drps').from('indicadores_saude_ocupacional')
  .select('*').eq('aplicacao_id', aplicacao_id).eq('setor_id', setor_id).single()

// 5. Controles implantados pela empresa
const controles = await supabase.schema('drps').from('empresa_controles')
  .select('controles_catalogo(codigo, nome)').eq('aplicacao_id', aplicacao_id)

// 6. Caracterização do setor
const caracterizacao = await supabase.schema('drps').from('caracterizacoes_setor')
  .select('processos_ambientes, atividades')
  .eq('aplicacao_id', aplicacao_id).eq('setor_id', setor_id).single()

// 7. Nomes dos tópicos
const topicos = await supabase.schema('drps').from('topicos')
  .select('id, codigo, nome').eq('versao_instrumento', 1)
```

### 2.4 Agente de Psicologia Organizacional — prompt base

```
Você é um psicólogo organizacional especialista em psicodinâmica do trabalho e gestão de riscos psicossociais. Sua análise é técnica, rigorosa e fundamentada em evidências. Nunca usa termos clínicos individuais — a unidade de análise é sempre o grupo, o setor e o ambiente de trabalho.

EMPRESA: {empresa.razao_social} | Segmento: {empresa.segmento}
SETOR ANALISADO: {setor.nome}
PROCESSOS E AMBIENTES: {caracterizacao.processos_ambientes}
ATIVIDADES: {caracterizacao.atividades}

ESCORES DRPS (escala 0-4, limiares: Baixa≤1,66 | Média>1,66≤2,32 | Alta>2,32):
{topicos.map(t => `${t.codigo} — ${t.nome}: ${escores[t.id]?.toFixed(2) ?? 'sem dados'} (${gravidade})`)}

AVALIAÇÃO QUALITATIVA DE PROBABILIDADE (pela psicóloga):
{avaliacoes.map(a => `${topico} — Prob: ${['','Baixa','Média','Alta'][a.classificacao]} | ${a.justificativa}`)}

INDICADORES DE SAÚDE OCUPACIONAL:
- Afastamentos: {b1_quantidade} | CID: {b1_cid10} | S-2210: {b1_registro_s2210}
- Atestados: CID {b2_cid_predominante} | Padrão: {b2_padrao} | Qtd: {b2_quantidade}
- CAT: {b3_quantidade} | Natureza: {b3_natureza} | S-2210 enviado: {b3_s2210_enviado}
- PCMSO atualizado: {b4_pcmso_atualizado} | S-2220: {b4_s2220_enviado}
- S-2240 coerente: {b5_coerente_s2240} | Divergências: {b5_divergencias}
- Observação avaliador: {observacao_avaliador}

CONTROLES PSICOSSOCIAIS JÁ IMPLANTADOS:
{controles.map(c => c.controles_catalogo.nome).join(', ') || 'Nenhum declarado'}

Produza a análise técnica psicossocial completa para este setor, estruturada em JSON conforme schema abaixo.
Fundamente cada análise nos 9 frameworks: JD-R, Karasek, Siegrist, Warr, Dejours, Clot, Lazarus & Folkman, Bion, Schein/Seligman.

SCHEMA JSON DE SAÍDA:
{
  "padrao_sistemico": "string — análise do padrão sistêmico do conjunto dos fatores",
  "topicos": [
    {
      "topico_codigo": "T01",
      "leitura_tecnica": "string",
      "correlacoes": "string",
      "hipotese_dinamica": "string",
      "trilhas_ativadas": ["1", "3"],
      "programas_sugeridos": ["nome do programa"],
      "dispositivos_sinalizados": ["nome do dispositivo ou null"],
      "alertas": "string ou null",
      "indicadores_monitoramento": ["indicador"],
      "acao_psicologica_inventario": "string max 120 chars"
    }
  ],
  "hierarquia_intervencao": ["T01", "T10", "T03"],
  "alertas_criticos": "string ou null",
  "recursos_protetivos": "string",
  "conclusao_tecnica_aep": "string — narrativa técnica para a seção 6 da AEP"
}
```

### 2.5 Agente de Gestão Organizacional — prompt base

```
Você é um especialista em gestão organizacional e gestão de pessoas. Traduz riscos psicossociais em ações estruturais concretas e impacto financeiro mensurável. Sua linguagem é de negócio — direta, baseada em dados, sem termos clínicos.

[mesmo contexto de empresa, setor, escores, avaliações, indicadores e controles]

Análise psicológica já realizada:
{output_agente_psicologia}

Produza o diagnóstico organizacional estruturado em JSON:

{
  "topicos": [
    {
      "topico_codigo": "T01",
      "diagnostico_estrutural": "string — causa raiz organizacional",
      "acoes": [
        {
          "descricao": "string",
          "responsavel_tipo": "RH | Liderança | Gestão | Externo",
          "prazo_referencia": "imediato | 30d | 60d | 90d",
          "complexidade": "baixa | media | alta",
          "indicador_resultado": "string"
        }
      ],
      "interdependencias": "string ou null",
      "acao_organizacional_inventario": "string max 120 chars"
    }
  ],
  "impacto_financeiro": {
    "absenteismo_estimado": "string com memória de cálculo",
    "risco_turnover": "string com estimativa",
    "risco_afastamento_previdenciario": "string",
    "risco_autuacao_nr1": "string",
    "risco_processo_trabalhista": "string — custo médio R$15k a R$80k por processo",
    "economia_estimada_intervencao": "string",
    "resumo_executivo": "string — 3-4 linhas para diretoria"
  }
}
```

### 2.6 Persistência do output — ✅ implementado (2026-05-19)

O upsert original foi substituído por INSERT com controle de `ativa`. Campos reais do banco:

```typescript
// 1. Desativar análises anteriores do mesmo setor
await supabase.schema('drps').from('analises_agente')
  .update({ ativa: false })
  .eq('aplicacao_id', aplicacao_id)
  .eq('setor_id', setor_id)
  .eq('ativa', true)

// 2. Inserir nova análise (outputs originais imutáveis)
await supabase.schema('drps').from('analises_agente')
  .insert({
    aplicacao_id,
    setor_id,
    psicologo_output_completo: resultadoPsicologia,  // nome real no banco
    gestao_output_completo: resultadoGestao,          // nome real no banco
    ativa: true,
    versao_prompt: VERSAO_PROMPT,   // ex: 'v1.1'
    gerado_em: new Date().toISOString(),
    gerado_por: userIdDoJWT,        // extraído do JWT da requisição
    psicologo_validado: false,
    gestao_validado: false,
    status_validacao: 'pendente',
  })
```

**Campos reais de `drps.analises_agente` (schema confirmado em produção):**
- `psicologo_output_completo` (JSONB) — output bruto imutável do Agente de Psicologia
- `gestao_output_completo` (JSONB) — output bruto imutável do Agente de Gestão
- `ativa` (BOOLEAN DEFAULT true) — controla qual análise está vigente
- `versao_prompt` (TEXT) — rastreabilidade do prompt usado
- `gerado_por` (UUID) — FK core.usuarios, extraído do JWT
- `status_validacao` (TEXT) — pendente/aprovado/editado/rejeitado
- `acoes_inventario` (JSONB) — preenchido após aprovação na aba A&A
- **Não existem:** `output_psicologia`, `output_gestao`, `modelo_usado`, `validado` (boolean global)

### 2.7 Resposta da Edge Function — SSE

A função retorna `text/event-stream` (SSE), não JSON direto. Eventos: `ping`, `status`, `result`, `error`.

```typescript
// Eventos enviados durante o processamento:
{ type: 'status', message: 'Buscando dados...' }
{ type: 'ping' }                                    // a cada chunk da Anthropic
{ type: 'result', psicologia: {...}, gestao: {...}, setor_id, gerado_em }
{ type: 'error', error: 'mensagem' }                // em caso de falha
```

Frontend consome via `fetch` + `ReadableStream` (não `sb.functions.invoke`).

### 2.8 Upsert + constraint UNIQUE — ✅ resolvido (2026-05-19)

- Constraint `UNIQUE (aplicacao_id, setor_id)` removida via migration 020
- Substituída por índice parcial: `CREATE UNIQUE INDEX WHERE ativa = true`
- Upsert eliminado; lógica atual: UPDATE ativa=false → INSERT (ver 2.6)

---

## 3. Aba Análise e Avaliação — integração com os agentes

### 3.1 Arquivo a modificar

**Arquivo:** `frontend/drps/painel.html`

### 3.2 O que substituir

A função `renderAnalise()` atual mostra apenas dados estáticos. Ela deve ser expandida para:

**a) Botão "Executar Agentes"** — chama a Edge Function

**b) Área de carregamento** — exibe estado enquanto os agentes processam

**c) Exibição do output do Agente de Psicologia** — por tópico expandível

**d) Exibição do output do Agente de Gestão** — por tópico expandível

**e) Ações de validação por item** — Aprovar / Editar texto do inventário

### 3.3 Nova estrutura da aba

```
[Header]
  Setor: [dropdown]
  [Botão: ▶ Executar Agentes]
  [Botão: ↺ Recarregar do banco] (se já existe output salvo)

[Estado: sem dados / carregando / erro / exibindo]

[Se output existe:]
  [Card: Padrão Sistêmico]
    texto do padrão_sistemico

  [Para cada tópico com dados:]
    [Card expansível: T01 — Assédio | Grav: 2.45 Alta | Prob: Alta | Nível: Crítico]
      [Aba: Psicologia]
        Leitura técnica
        Correlações
        Hipótese dinâmica
        Trilhas ativadas: [badge]
        Programas sugeridos: [lista]
        Alertas: [se houver]
        Indicadores de monitoramento
        ---
        Medida Proposta (Inventário):
        [textarea editável — pré-preenchida com acao_psicologica_inventario]
        [Botão: ✓ Aprovar psicológica]

      [Aba: Gestão]
        Diagnóstico estrutural
        Ações: [lista com responsável, prazo, complexidade]
        ---
        Medida Proposta (Inventário):
        [textarea editável — pré-preenchida com acao_organizacional_inventario]
        [Botão: ✓ Aprovar organizacional]

  [Card: Hierarquia de Intervenção]
  [Card: Alertas Críticos] (se houver)
  [Card: Recursos Protetivos]

  [Seção: Impacto Financeiro (Gestão)]
    absenteismo | turnover | afastamento | autuação | processo trabalhista
    Economia estimada | Resumo executivo para diretoria
```

### 3.4 Funções JS a criar/modificar

```javascript
// Chama a Edge Function
async function executarAgentes(setorId) {
  const resp = await sb.functions.invoke('agente-psicossocial', {
    body: { aplicacao_id: aplicacaoAtual.id, setor_id: setorId, modo: 'ambos' }
  });
  // Tratar erro, salvar no state, chamar renderAnaliseOutput()
}

// Carrega output já salvo do banco
async function carregarAnaliseExistente(setorId) {
  const { data } = await sb.schema('drps').from('analises_agente')
    .select('*').eq('aplicacao_id', aplicacaoAtual.id).eq('setor_id', setorId).single();
  // Salvar no state, chamar renderAnaliseOutput()
}

// Renderiza o output (psicologia + gestão)
function renderAnaliseOutput(psicologia, gestao) { ... }

// Aprova uma ação e salva no campo acoes_inventario
async function aprovarAcaoInventario(setorId, topicoCodigo, tipoPsico, textoAprovado) {
  // Atualiza drps.analises_agente.acoes_inventario (jsonb)
  // Formato: { "T01": { "psicologica": "...", "organizacional": "..." }, ... }
}
```

### 3.5 Variáveis de estado a criar

```javascript
let analiseMap = {}; // setorId → { psicologia: {}, gestao: {}, validado: bool, acoes_inventario: {} }
```

---

## 4. Inventário — coluna Indicadores de Saúde Ocupacional

### 4.1 Arquivo a modificar

**Arquivo:** `frontend/drps/painel.html`

### 4.2 O que adicionar

Na função `renderInventarioDoc()`, após a coluna "Medidas Existentes" (ou como penúltima coluna antes de Prob/Grav/Nível), adicionar:

**Nova coluna no cabeçalho:**
```
Indicadores de Saúde Ocupacional
```

**Nova célula por linha do inventário:**
```javascript
// Para cada linha do inventário (por setor):
const iso = indicadoresMap[setor.id];
let isoTexto = '—';
if (iso) {
  const partes = [];
  if (iso.b1_cid10)    partes.push(`CID: ${iso.b1_cid10}`);
  if (iso.b3_quantidade > 0) partes.push(`CAT: ${iso.b3_quantidade}`);
  if (iso.b5_coerente_s2240 === false) partes.push('S-2240: divergência');
  isoTexto = partes.join(' · ') || 'Sem registros';
}
```

### 4.3 Coluna na tabela `renderInventarioDoc`

Inserir após a coluna `medidasExistentes`:
```javascript
rows.push({
  // ... campos existentes ...
  indicadores_so: isoTexto,
})
```

E no HTML da tabela:
```html
<th>Indicadores SO</th>
<!-- ... -->
<td>${escapeHtml(row.indicadores_so)}</td>
```

---

## 5. Ordem de implementação recomendada

```
Passo 1 — Executar migrations 015 e 016 no Supabase (manual)

Passo 2 — Indicadores de Saúde Ocupacional (UI na aba Qualitativa)
  Arquivo: frontend/drps/painel.html
  Tempo estimado: 1 sessão

Passo 3 — Edge Function agente-psicossocial
  Arquivo: supabase/functions/agente-psicossocial/index.ts
  Tempo estimado: 1-2 sessões

Passo 4 — Aba Análise e Avaliação (integração com agentes)
  Arquivo: frontend/drps/painel.html
  Depende do Passo 3
  Tempo estimado: 1-2 sessões

Passo 5 — Inventário: coluna Indicadores SO
  Arquivo: frontend/drps/painel.html
  Depende do Passo 2
  Tempo estimado: 0,5 sessão
```

---

## 6. Arquivos que NÃO devem ser tocados nesta fase

- `frontend/drps/formulario.html` — coleta anônima funcionando
- `frontend/index.html` e `frontend/admin/index.html` — gestão de aplicações funcionando
- `migrations/` — apenas executar as existentes, não criar novas
- `frontend/shared/design-system.js` — não modificar

---

## 7. Regras obrigatórias para implementação

1. **Linguagem dos agentes**: nunca usar termos clínicos individuais. Sempre grupo, setor, ambiente.
2. **Responsabilidade técnica**: agentes sugerem → `validado: false` → Dra. Cláudia aprova → `validado: true`.
3. **Medida Proposta no Inventário**: máximo 120 caracteres por ação (psicológica + organizacional).
4. **T09 Alto/Crítico**: nenhum programa sugerido antes de reorganização estrutural.
5. **Programas EAD (24, 25, 26, 31)**: sempre complementares, nunca intervenção principal.
6. **RLS**: toda query usa `sb.schema('drps')` — nunca schema público.
7. **Commit + push**: toda alteração deve ser commitada e enviada ao GitHub.

---

*Spec gerada a partir do PRD v1.1 — Maio 2026.*
*Atualizada em Maio 2026 — Fase 1 concluída na íntegra.*
