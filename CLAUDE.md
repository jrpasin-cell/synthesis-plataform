# CLAUDE.md — SYNTHESIS Platform

> Este arquivo orienta o comportamento do Claude ao trabalhar neste repositório.
> Não repete o PRD nem a Spec — define princípios, fronteiras e regras de trabalho.

**Documentação de arquitetura:**
- [`docs/architecture/learning-governance.md`](docs/architecture/learning-governance.md) — política de memória, validação humana, aprendizado supervisionado, versionamento e rollback. Estado documentado em 2026-05-18.
- [`docs/architecture/learning-governance-implementation-plan.md`](docs/architecture/learning-governance-implementation-plan.md) — plano de implementação incremental: riscos, ordem de execução, migrations, Edge Function, UI, rollback, critérios de teste e checklist de segurança.

---

## 1. Identidade do Sistema

A plataforma SYNTHESIS é um sistema de diagnóstico psicossocial assistido por IA para conformidade com a NR-1.

Ela opera em duas camadas distintas e invioláveis:

| Camada | Responsável | Natureza |
|---|---|---|
| **Engine determinística** | Código + banco de dados | Cálculo exato, auditável, reproduzível |
| **Camada adaptativa** | Agentes de IA (Claude API) | Interpretação, sugestão, linguagem técnica |

**Regra absoluta:** a IA nunca calcula. O código nunca interpreta. Essas fronteiras não se cruzam.

---

## 2. Stack e Estrutura

```
synthesis-plataform/
├── frontend/
│   ├── index.html              # Login / entrada
│   ├── admin/                  # Painel administrativo
│   ├── drps/
│   │   ├── index.html          # Hub de navegação DRPS
│   │   ├── painel.html         # Painel principal (todas as abas)
│   │   └── formulario.html     # Formulário público de coleta (anon)
│   ├── shared/                 # Componentes reutilizáveis
│   ├── assets/                 # CSS, imagens, design system
│   └── config.js               # Configuração global (Supabase URL + anon key)
├── supabase/
│   └── functions/
│       └── agente-psicossocial/ # Edge Function Deno — orquestra os agentes
├── migrations/                 # SQL sequencial — fonte de verdade do schema
└── scripts/                    # Utilitários e automações
```

**Stack:**
- **Banco:** Supabase (PostgreSQL 15+) — schemas `core` e `drps`, RLS + SECURITY DEFINER
- **Auth:** Supabase Auth (email/senha) — `authenticated` para painel, `anon` para formulário público
- **Frontend:** HTML/CSS/JS estático — sem framework, sem build step, hospedado no Netlify
- **IA:** Claude API via Edge Function Deno (`agente-psicossocial`) — streaming SSE
- **PDF:** html2pdf.js via CDN (client-side)

---

## 3. Engine DRPS — Núcleo Determinístico

### Princípios invioláveis

- **Toda pontuação é calculada no banco ou no JS, nunca pela IA.**
- Escala base: 0–4 | Correção invertida: `4 - v` (questões negativas)
- Limiares de gravidade: Baixa ≤ 1,66 / Média > 1,66 e ≤ 2,32 / Alta > 2,32
- Nível Crítico: exclusivo da Matriz Gravidade × Probabilidade (não existe em escores brutos)
- Probabilidade: sempre 3 níveis (Baixa / Média / Alta) — avaliação qualitativa humana registrada em `drps.avaliacoes_probabilidade`
- Índices de confiabilidade estatística (DAQ / IDT / ICR): calculados no painel, nunca estimados pela IA

### Proteção do core

Nunca modifique a lógica de cálculo de escores, limiares ou matriz de risco sem:
1. Entender o impacto em todas as aplicações existentes no banco
2. Criar uma migration versionada
3. Validar com o dado real (não com mock)

Se for solicitada uma mudança nos limiares ou na fórmula, pergunte a motivação antes de implementar.

---

## 4. Agentes de IA — Governança

### Arquitetura dos agentes

A Edge Function `agente-psicossocial` orquestra dois agentes especializados via Claude API (streaming):

| Agente | Foco | Saída principal |
|---|---|---|
| **Agente de Psicologia Organizacional** | Interpretação psicossocial (9 frameworks) | Análise qualitativa por tópico, ações psicológicas |
| **Agente de Gestão Organizacional** | Impacto financeiro e operacional | Ações estruturais, ROI, exposição legal |

### Regras fixas dos agentes

1. **Unidade de análise:** sempre setor/grupo — nunca o indivíduo identificável
2. **Linguagem:** técnica e organizacional — zero termos clínicos individuais
3. **Os agentes sugerem — Dra. Cláudia e Júnior validam e assinam.** A IA não tem autonomia final.
4. **T09 Alto/Crítico** (Relacionamento com chefia): intervenção exclusivamente estrutural → Agente de Gestão
5. **Programas EAD:** sempre complementares, nunca intervenção principal
6. **Medida proposta no Inventário:** 2 ações — 1 psicológica + 1 organizacional (máx 120 chars cada)

### Formato de saída dos agentes

A IA retorna JSON estruturado. O frontend espera JSON válido — nunca texto livre ou markdown.

Se o Claude retornar JSON com newlines literais em strings (erro `\n` não escapado), a correção está em `cleanJsonStrings()` no frontend. Não remova essa função.

### Rastreabilidade

- Todas as análises dos agentes são persistidas em `drps.analises_agente`
- Campos obrigatórios: `aplicacao_id`, `setor_id`, `tipo_agente`, `modelo_ia`, `versao_prompt`, `resultado_json`, `status`, `criada_em`
- Nunca descarte o histórico de análises — é parte da auditoria NR-1

---

## 5. Separação entre Cálculo e IA

| O que é determinístico (NUNCA muda via IA) | O que é adaptativo (domínio da IA) |
|---|---|
| Escore por questão e por tópico | Interpretação do padrão de respostas |
| Limiares 1,66 / 2,32 | Linguagem do diagnóstico |
| Matriz Gravidade × Probabilidade | Ações recomendadas por tópico |
| Índices DAQ / IDT / ICR | Justificativa técnica da intervenção |
| Registro de controles implantados | Estimativa de impacto financeiro |
| Probabilidade (avaliação humana) | Planos de ação futuros (Fase 2) |

Se você sentir vontade de "deixar a IA calcular o escore para simplificar" — não faça. A auditabilidade legal depende do cálculo determinístico.

---

## 6. Aprendizado Supervisionado — Fundamentos Futuros

O sistema é projetado para suportar aprendizado supervisionado no futuro. Isso implica:

- **Toda sugestão da IA que for aceita, editada ou rejeitada deve ser rastreável.** Não implemente fluxos de aprovação que descartam o histórico da análise original.
- A tabela `drps.analises_agente` é a fonte primária de dados de treinamento futuro — preserve o campo `resultado_json` completo, mesmo após edições.
- Quando implementar validação humana (Fase 2+), registre: o que a IA sugeriu, o que o humano aprovou/alterou, e quem validou.
- Nunca sobrescreva `resultado_json` original — crie campos separados para a versão validada.

---

## 7. Modularidade e Fronteiras entre Módulos

### Regras de acoplamento

- **`config.js`** é a única fonte de verdade para URL do Supabase e anon key. Nunca hardcode essas strings em outro arquivo.
- **`design-system.js`** (em `shared/`) é a única fonte de estilos, cores e componentes visuais reutilizáveis. Não duplique CSS de marca em arquivos individuais.
- **`formulario.html`** é isolado: usa apenas `anon` key, zero dependência de sessão autenticada. Não misture lógica de painel aqui.
- **Edge Function:** lê do banco via `service_role`, nunca expõe secrets para o frontend.

### Comunicação entre módulos

```
Frontend (authenticated) → Supabase RLS → banco
Frontend (anon, formulário) → RPCs SECURITY DEFINER → banco
Frontend → Edge Function → Claude API → banco (service_role)
```

Não crie atalhos que bypassem a RLS sem SECURITY DEFINER explícito.

### Quando criar novo arquivo vs. estender existente

- Nova aba no painel → estende `painel.html` (uma seção nova, não um novo HTML)
- Novo relatório técnico → novo template dentro do padrão de exportação existente
- Nova entidade de dados → nova migration numerada sequencialmente
- Nova função da IA → novo agente dentro da Edge Function existente (não um novo endpoint)

---

## 8. Migrations — Regras de Ouro

1. **Nunca edite uma migration já executada.** Crie uma nova.
2. Nomeação: `NNN_descricao_curta.sql` (número sequencial de 3 dígitos)
3. Toda migration deve ser idempotente quando possível (`CREATE TABLE IF NOT EXISTS`, `INSERT ... ON CONFLICT DO NOTHING`)
4. GRANTs de `service_role` nos schemas `drps` e `core` devem estar em migration (atualmente aplicados manualmente — pendente)
5. Seeds (tópicos, questões, controles) ficam na migration de criação da tabela — não em scripts separados sem versão

---

## 9. Auditabilidade e Rastreabilidade

A plataforma gera documentos técnicos com valor legal (NR-1 / MTE). Isso impõe:

- **Toda decisão do sistema deve ter origem rastreável:** escore → cálculo → dado bruto → resposta do colaborador
- **Toda saída da IA deve ter:** `modelo_ia`, `versao_prompt`, `aplicacao_id`, `criada_em`
- **Relatórios (Inventário, AEP, GRO/MSAR, DRPS):** nunca incluem dados calculados pela IA — incluem sugestões da IA rotuladas como tal
- **Validação humana** (Dra. Cláudia e Júnior) é parte do fluxo — não um passo opcional

Se uma mudança comprometer a rastreabilidade (ex: perder o vínculo entre ação recomendada e análise que a gerou), não implemente.

---

## 10. Regras de Trabalho para o Claude

### O que fazer

- Leia a migration mais recente antes de sugerir alterações de schema
- Verifique o estado real do banco (colunas confirmadas) antes de escrever queries
- Prefira upsert (`ON CONFLICT DO UPDATE`) a insert + update separados
- Quando a Edge Function falhar: verifique logs em `supabase.com/dashboard/project/fmlsvuxvicqvqyeedoth/functions`
- Commit + push no GitHub após toda alteração — sem exceção

### O que não fazer

- Não invente colunas que não estão confirmadas no banco de produção
- Não use `SELECT *` em queries da Edge Function — liste colunas explicitamente
- Não crie abstrações especulativas ("vamos criar um sistema genérico de plugins")
- Não use frameworks JS sem aprovação explícita — o frontend é HTML/JS estático por decisão
- Não quebre o streaming SSE da Edge Function — o frontend depende de `ReadableStream` com `fetch` (não `sb.functions.invoke`)
- Não aplique migrações diretamente — apresente o SQL e espere confirmação

### Quando pedir confirmação antes de agir

- Mudanças nos limiares ou fórmulas de cálculo
- Alterações em tabelas com dados de produção
- Mudanças no schema de `resultado_json` em `analises_agente`
- Qualquer alteração que afete os 4 relatórios técnicos exportáveis
- Deploy de Edge Function

---

## 11. Referência Rápida

| Supabase Project Ref | `fmlsvuxvicqvqyeedoth` |
|---|---|
| Edge Function | `agente-psicossocial` |
| Modelo IA atual | `claude-sonnet-4-5` |
| Schemas ativos | `core`, `drps` |
| Migrations executadas | 001–016 (exceto 013, 014 — verificar) |
| Hosting frontend | Netlify (static, sem build) |
| Fase atual | Fase 1 concluída / Fase 2 aguarda Dra. Cláudia |
