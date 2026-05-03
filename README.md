# SYNTHESIS Platform

Plataforma multimódulo da **SYNTHESIS — Psicologia e Consultoria Organizacional**.

## Módulos

| Módulo | Status | Descrição |
|--------|--------|-----------|
| **DRPS** — Diagnóstico de Riscos Psicossociais | 🚧 em construção (piloto) | Aplicação do instrumento DRPS conforme NR-1, com painel de confiabilidade, matriz de risco e plano de ação. |
| **Canal de Escuta** | 📦 separado em `canal-escuta-synthesis` (a migrar) | Recebimento e tratamento de manifestações. |
| **IMGL** | 🔮 futuro | Índice de Maturidade em Gestão da Liderança. |

## Stack

- **Banco**: Supabase (PostgreSQL 15+) — schemas separados por módulo (`core`, `drps`, `canal`, `imgl`)
- **Auth**: Supabase Auth (e-mail/senha)
- **Frontend**: HTML/CSS/JS estático (sem build) — hospedado no Netlify
- **Migrations**: SQL puro versionado em `/migrations`

## Estrutura

```
synthesis-platform/
├── migrations/          SQL versionado (001_..., 002_..., etc.)
├── frontend/            HTML estático (login, dashboards, formulários)
├── scripts/             utilitários (seeds, exports, manutenção)
└── README.md
```

## Como rodar uma migration

```bash
# 1. Configurar token (uma vez)
export SUPABASE_ACCESS_TOKEN=<personal-access-token>

# 2. Login + link
supabase login --token $SUPABASE_ACCESS_TOKEN
supabase link --project-ref fmlsvuxvicqvqyeedoth

# 3. Push das migrations
supabase db push
```

## Convenções

- IDs: `uuid` (gen_random_uuid())
- Timestamps: `timestamptz`
- Nomes: snake_case em PT-BR (`razao_social`, `criada_em`)
- Indexes: `<tabela>_<coluna>_idx`
- Schemas Postgres por módulo

## Responsável técnico

Dra. Cláudia Scheneider — CRP 06/228061
