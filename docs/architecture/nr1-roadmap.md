# Roadmap de Implementação — Fechamento das Lacunas NR-1 (Fases 4–6)

> **Objetivo:** transformar as 4 lacunas críticas (🔴) do [`nr1-workflow.md`](nr1-workflow.md) em um
> plano de implementação sequenciado, que fecha o **ciclo de gestão** do GRO e completa a
> conformidade da plataforma com a NR-1.
>
> **Base:** [`nr1-workflow.md`](nr1-workflow.md) (fluxograma) + [`nr1-analise-lacunas.md`](nr1-analise-lacunas.md)
> (cruzamento exigências × features).
>
> **Princípios herdados do [`CLAUDE.md`](../../CLAUDE.md):**
> - A IA **sugere**, a engine **calcula**, o humano (Dra. Cláudia / Júnior) **valida e assina**.
> - Toda mudança de schema vira **migration versionada** (próxima = `021_...`), idempotente.
> - Não aplicar migrations direto — **apresentar o SQL e aguardar confirmação**.
> - Nunca quebrar a separação cálculo×IA nem a rastreabilidade.

---

## Visão geral — por que esta ordem

As 4 lacunas têm dependência entre si. O **Plano de Ação é o alicerce**: sem ele não há o que
acompanhar, aferir nem revisar. Daí a sequência:

```mermaid
flowchart LR
  M1["Marco 1<br/>Plano de Ação"] --> M2["Marco 2<br/>Acompanhamento + Aferição"]
  M2 --> M3["Marco 3<br/>Reavaliação periódica"]
  M1 -.-> M4["Marco 4<br/>Comunicação aos trabalhadores"]
  M2 -.-> M4
```

| Marco | Lacuna (flag) | Exigência NR-1 | Depende de |
|---|---|---|---|
| **1** | Plano de Ação exportável | 1.5.5.2 / 1.5.7 (3º doc obrigatório do PGR) | Inventário (já existe) |
| **2** | Acompanhamento + aferição de eficácia | 1.5.5.3 / 1.5.5.3.2 | Marco 1 |
| **3** | Reavaliação periódica (2 anos / 6 situações) | 1.5.4.4.6 | Ciclo completo (M1+M2) |
| **4** | Comunicação aos trabalhadores | 6.3 (Manual GRO) | Marco 1 (e Inventário) |

> ✅ **Marco 1 já completa os 3 documentos obrigatórios do PGR** (Inventário + Critérios/MSAR já
> existem; falta o Plano de Ação). É o maior ganho de conformidade por esforço.

---

## Marco 1 — Plano de Ação exportável 🔴 (prioridade máxima)

**Por que:** é o documento NR-1 obrigatório que falta. Hoje as ações da IA alimentam só a coluna
"medida proposta" do Inventário — não há um Plano de Ação autônomo com cronograma, responsável,
acompanhamento e aferição (subitem 1.5.5.2.2).

**O que já existe (reaproveitar):**
- Tabela `drps.planos_acao` (`titulo, descricao, responsavel_id, prazo, prioridade, status, evidencias, concluida_em, topico_id, setor_id`) — **subutilizada**.
- `drps.analises_agente.acoes_inventario` (JSONB) — ações psicológica + organizacional já validadas por tópico/setor.
- Critério de priorização por nº de trabalhadores expostos — já descrito no relatório Critérios/MSAR.

**O que construir:**
1. **Geração assistida:** ao aprovar as ações na aba Análise & Avaliação, materializar registros em
   `drps.planos_acao` (1 ação → 1 linha), herdando `topico_id`, `setor_id`, prioridade (do nível de
   risco) e a `descricao` validada.
2. **Hierarquia das medidas (NR-1):** classificar cada ação na hierarquia oficial
   (evitar → eliminar → coletiva → administrativa/organização → EPI) — campo novo `tipo_medida`.
   *(migration 021)*
3. **Prazo automático pela classificação + refino por nº de expostos** (Crítico→imediato, etc.),
   editável pela psicóloga.
4. **UI:** nova aba/seção "Plano de Ação" no `painel.html` (estende, não cria HTML novo) — lista
   editável por setor/tópico com responsável, prazo, prioridade.
5. **Relatório exportável:** `renderPlanoAcaoDoc()` → **4º documento técnico** (junto de Inventário,
   AEP, Critérios/MSAR), no mesmo padrão de exportação PDF.

**Entregável:** documento "Plano de Ação" exportável, vinculado ao Inventário (cada risco → ação).
**Definição de pronto:** todo risco classificado ≥ moderado no Inventário tem ≥1 ação no Plano com
responsável, prazo e prioridade; PDF gerado.

---

## Marco 2 — Acompanhamento + aferição de eficácia 🔴

**Por que:** a NR-1 exige GRO **vivo** — registrar execução das medidas (1.5.5.3.1) e **aferir a
eficácia** (1.5.5.3.2). Sem isso o plano "morre no papel" (auto de infração por item não executado).

**O que já existe:** `planos_acao.status` (pendente/em_andamento/concluida/cancelada),
`evidencias` (JSONB), `concluida_em`.

**O que construir:**
1. **Fluxo de execução:** transições de status com data real + anexo de evidência (`evidencias`).
2. **Aferição de eficácia:** por ação, registrar `indicador_resultado` + resultado medido e um
   veredito (eficaz / parcial / ineficaz). *(migration 022 — tabela `drps.acompanhamentos` ou
   colunas em `planos_acao`)*
3. **Reavaliação do risco residual:** após medida eficaz, permitir recalcular/registrar o novo nível
   do risco (alimenta a reavaliação — alínea "a" do 1.5.4.4.6). Mantém histórico (não sobrescreve).
4. **UI:** painel de acompanhamento (% executado, atrasados, eficácia) por aplicação/setor.

**Entregável:** painel de acompanhamento + registro auditável de execução e eficácia.
**Definição de pronto:** cada ação concluída tem data, evidência e veredito de eficácia; risco
residual registrado quando aplicável.

---

## Marco 3 — Reavaliação periódica (ciclo PDCA) 🔴

**Por que:** revisão obrigatória **a cada 2 anos** ou em qualquer das **6 situações** do subitem
1.5.4.4.6 (após medidas; mudanças; ineficácia; acidente/doença; novo requisito legal; solicitação
de trabalhador/CIPA).

**O que já existe:** `drps.aplicacoes` com datas; histórico de análises preservado.

**O que construir:**
1. **Campo `data_proxima_revisao`** em `aplicacoes` (default = finalização + 2 anos). *(migration 023)*
2. **Gatilhos das 6 situações:** marcar a aplicação como "revisão recomendada" quando ocorrer
   um dos eventos (ex.: indicador SO novo, ação ineficaz no Marco 2, CAT registrada).
3. **Alerta no dashboard** (admin/painel): aplicações vencendo ou com gatilho disparado.
4. **Nova aplicação de revisão** vinculada à anterior (clona setores/caracterização, mantém linhagem).

**Entregável:** alerta de revisão + criação de ciclo de revisão rastreável.
**Definição de pronto:** toda aplicação finalizada tem data de próxima revisão e aparece no alerta
ao vencer ou quando um gatilho dispara.

---

## Marco 4 — Comunicação aos trabalhadores 🔴 (pode rodar em paralelo após M1)

**Por que:** a NR-1 (e o Manual GRO, item 6.3) exige **comunicar aos trabalhadores** os riscos
consolidados no Inventário e as medidas do Plano de Ação — via de mão dupla.

**O que construir:**
1. **Devolutiva setorial anônima:** documento/painel com riscos do setor + medidas previstas
   (nível setor/grupo, **nunca individual** — mantém a regra inviolável da plataforma).
2. **Canal de distribuição:** PDF de devolutiva e/ou link público (reusar padrão `anon` do
   `formulario.html`), com registro de que a comunicação ocorreu (evidência p/ fiscalização).
3. *(Sinergia futura: integrar com o módulo Canal de Escuta.)*

**Entregável:** devolutiva de resultados e medidas aos trabalhadores + evidência da comunicação.
**Definição de pronto:** cada aplicação finalizada gera uma devolutiva setorial e registra a
comunicação.

---

## Flags amarelas (🟡) — refinamentos, fora do caminho crítico

Não bloqueiam conformidade básica; encaixam quando houver folga ou junto ao marco relacionado:

| Flag | Encaixe sugerido |
|---|---|
| Severidade — documentar metodologia (escore vs pior consequência) | Texto no relatório Critérios/MSAR — **rápido, alto valor** em fiscalização |
| Caracterização da exposição estruturada (tempo/freq/intensidade) | Junto ao Inventário (campos em `caracterizacoes_setor`) |
| Agravos contextuais (hoje hardcoded) | Refino do Inventário / saída da IA |
| Amostragem estatística mínima (95%) | Fase de planejamento da coleta |
| Sinalização automática de AET | Junto ao Marco 3 (gatilhos) |
| Política de retenção de 20 anos | Junto ao Marco 3 |

> 💡 **Quick win independente:** documentar a metodologia de **severidade** no MSAR é barato e
> aumenta muito a segurança técnica numa fiscalização — vale fazer antes mesmo do Marco 1.

---

## Observações para o dev

- Schema novo sempre via migration numerada (próximas: 021, 022, 023…), idempotente, com GRANTs.
- Reaproveitar `planos_acao` e `analises_agente.acoes_inventario` antes de criar tabelas novas.
- Manter a separação **cálculo (determinístico) × IA (sugestão) × validação humana**.
- Não quebrar o streaming SSE da Edge Function nem a rastreabilidade (histórico imutável).
- Apresentar o SQL das migrations e aguardar confirmação antes de aplicar (regra do `CLAUDE.md`).
