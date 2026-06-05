# Workflow DRPS × NR-1 — Passo a passo, features e flags de implementação

> Fluxo completo do GRO/diagnóstico de riscos psicossociais (NR-1), mapeado contra as **features
> que a plataforma `synthesis-plataform` já tem** (✅) e com **flags das lacunas** a implementar
> (🟡 atenção / 🔴 crítica). Base: `banco-riscos-psicossociais.md` + `analise-lacunas-drps-nr1.md`.
>
> O diagrama abaixo é **Mermaid** — renderiza automaticamente no GitHub, VS Code (extensão
> Mermaid) e na maioria dos leitores de markdown.

## Legenda

| Símbolo | Significado |
|---|---|
| ✅ | Feature **já existe** na plataforma |
| 🟡 | **Parcial / ponto de atenção** — flag de melhoria |
| 🔴 | **Lacuna crítica** — flag obrigatória (exigência normativa) |
| ⬜ | Etapa de **processo** (humana, fora do software) |

---

## Fluxograma

```mermaid
flowchart TB
  classDef ok fill:#d4edda,stroke:#28a745,color:#155724;
  classDef parcial fill:#fff3cd,stroke:#ffc107,color:#856404;
  classDef lacuna fill:#f8d7da,stroke:#dc3545,color:#721c24;
  classDef proc fill:#e2e3e5,stroke:#6c757d,color:#383d41;

  subgraph F0["FASE 0 — Preparação e Planejamento"]
    A0["✅ Cadastro da empresa<br/>porte, regime, RH, CIPA · core.empresas"]:::ok
    A1["✅ Conhecer processos e atividades<br/>drps.caracterizacoes_setor"]:::ok
    A2["✅ Definir critérios do GRO<br/>gradações + matriz · Relatório Critérios GRO/MSAR"]:::ok
    A3["✅ Definir setores / unidades de avaliação<br/>drps.setores"]:::ok
    A4["🟡 Planejar amostragem 95% confiança<br/>FLAG: cálculo de amostra mínima ausente"]:::parcial
    A5["⬜ Rapport com a liderança<br/>(processo — fora do sistema)"]:::proc
  end

  subgraph F1["FASE 1 — Coleta"]
    B0["✅ Aplicar instrumento 50q / 13 tópicos<br/>formulario.html (anônimo)"]:::ok
    B1["✅ Sigilo / anonimato<br/>ip_hash, sem identificação"]:::ok
    B2["⬜ Rapport + leitura das perguntas<br/>(processo)"]:::proc
    B3["✅ Encerramento da coleta<br/>trigger auto-encerrar"]:::ok
  end

  subgraph F2["FASE 2 — Análise / Diagnóstico"]
    C0["✅ Escores por tópico (determinístico)"]:::ok
    C1["✅ Índices de confiabilidade DAQ/IDT/ICR"]:::ok
    C2["🟡 Gravidade por escore<br/>FLAG: documentar severidade vs 'pior consequência' NR-1"]:::parcial
    C3["✅ Probabilidade qualitativa + fontes geradoras<br/>drps.avaliacoes_probabilidade"]:::ok
    C4["✅ Indicadores de Saúde Ocupacional / eSocial<br/>S-2210/2220/2240"]:::ok
    C5["✅ Matriz Gravidade × Probabilidade → Nível"]:::ok
    C6["✅ Análise IA (2 agentes) + validação humana<br/>drps.analises_agente"]:::ok
  end

  subgraph F3["FASE 3 — Documentação · Inventário · Critérios · AEP"]
    D0["✅ Caracterização processos/atividades"]:::ok
    D1["🟡 Possíveis agravos à saúde<br/>FLAG: hardcoded por tópico → tornar contextual"]:::parcial
    D2["🟡 Caracterização da exposição<br/>FLAG: campos estruturados tempo/freq/intensidade"]:::parcial
    D3["✅ Inventário de Riscos (gerar)"]:::ok
    D4["✅ Documento de Critérios GRO/MSAR"]:::ok
    D5["✅ AEP Psicossocial"]:::ok
    D6["🟡 Sinalizar necessidade de AET<br/>FLAG: gatilho automático ausente (17.3.2)"]:::parcial
  end

  subgraph F4["FASE 4 — Plano de Ação"]
    E0["🔴 Gerar Plano de Ação exportável<br/>FLAG CRÍTICA: tabela planos_acao existe, falta produto"]:::lacuna
    E1["🔴 Cronograma + responsável nominal<br/>FLAG: campos existem, falta fluxo/UI"]:::lacuna
    E2["🔴 Hierarquia das medidas + prioridade por nº expostos<br/>FLAG: estruturar (critério já no MSAR)"]:::lacuna
    E3["🔴 Comunicação aos trabalhadores<br/>FLAG: módulo de devolutiva ausente"]:::lacuna
  end

  subgraph F5["FASE 5 — Implementação e Acompanhamento · GRO vivo"]
    G0["🔴 Registrar execução das medidas<br/>FLAG: não implementado (1.5.5.3)"]:::lacuna
    G1["🔴 Aferição de eficácia<br/>FLAG: não implementado (1.5.5.3.2)"]:::lacuna
    G2["🔴 Monitoramento contínuo"]:::lacuna
  end

  subgraph F6["FASE 6 — Revisão / Ciclo PDCA"]
    H0["🔴 Reavaliação a cada 2 anos ou 6 situações<br/>FLAG: alerta de ciclo ausente (1.5.4.4.6)"]:::lacuna
    H1["🟡 Retenção do histórico por 20 anos<br/>FLAG: política formal ausente"]:::parcial
  end

  A0-->A1-->A2-->A3-->A4-->A5-->B0
  B0-->B1-->B2-->B3-->C0
  C0-->C1-->C2-->C3-->C4-->C5-->C6-->D0
  D0-->D1-->D2-->D3-->D4-->D5-->D6-->E0
  E0-->E1-->E2-->E3-->G0
  G0-->G1-->G2-->H0
  H0-->H1
  H1-.->|loop de melhoria contínua|A1
```

---

## Flags de implementação (acionável)

Consolidação das flags do fluxograma, em ordem de prioridade.

| # | Flag | Fase | Prioridade | O que falta | Onde encaixa (feature existente) |
|---|---|---|---|---|---|
| 1 | **Plano de Ação exportável** | F4 | 🔴 Crítica | Documento NR-1 com cronograma, responsável, acompanhamento e aferição | tabela `planos_acao` + ações sugeridas pela IA |
| 2 | **Acompanhamento + aferição de eficácia** | F5 | 🔴 Crítica | Registro de execução das medidas + medição de resultado | `planos_acao.status` / `evidencias` |
| 3 | **Reavaliação periódica (2 anos / 6 situações)** | F6 | 🔴 Crítica | Alerta e controle de ciclo de revisão | `drps.aplicacoes` (datas) |
| 4 | **Comunicação aos trabalhadores** | F4 | 🔴 Alta | Módulo de devolutiva dos riscos e medidas | — (novo) |
| 5 | **Severidade — alinhar/documentar** | F2 | 🟡 Alta | Justificar metodologia (escore vs pior consequência) no MSAR | Relatório Critérios GRO/MSAR |
| 6 | **Caracterização da exposição estruturada** | F3 | 🟡 Média | Campos tempo/frequência/intensidade | `caracterizacoes_setor` |
| 7 | **Agravos contextuais** | F3 | 🟡 Média | Tornar específico do contexto (hoje genérico) | `AGRAVOS_SAUDE` (painel) |
| 8 | **Amostragem estatística (95%)** | F0 | 🟡 Média | Cálculo de amostra mínima representativa | `aplicacoes` / `setores` |
| 9 | **Sinalização de AET** | F3 | 🟡 Média | Gatilho automático quando AET é exigida (17.3.2) | `avaliacoes` / `analises_agente` |
| 10 | **Retenção 20 anos** | F6 | 🟡 Baixa | Política formal de retenção | — |

---

## Leitura rápida do diagrama

- **Verde (✅) domina as Fases 0 a 3** → a plataforma faz **muito bem o diagnóstico**:
  preparação, coleta, análise e a documentação (Inventário + Critérios GRO/MSAR + AEP).
- **Vermelho (🔴) concentra-se nas Fases 4 a 6** → a lacuna é o **ciclo de gestão pós-diagnóstico**:
  Plano de Ação → execução → acompanhamento → reavaliação. É o que falta para fechar o
  **"GRO vivo"** exigido pela NR-1.
- As flags amarelas (🟡) são **refinamentos** que aumentam robustez técnica e segurança em
  fiscalização, mas não bloqueiam a conformidade básica.

> **Resumo de uma linha:** o fluxo verde já entrega o diagnóstico; fechar os blocos vermelhos
> (Fases 4–6) transforma a ferramenta de "diagnóstico" em "gestão completa do risco psicossocial".
