-- 018_analises_agente_schema.sql
-- Documenta o estado real de drps.analises_agente (criada manualmente em produção).
-- Em produção: no-op (IF NOT EXISTS). Em ambiente novo: cria a tabela do zero.

CREATE TABLE IF NOT EXISTS drps.analises_agente (
  id                         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  aplicacao_id               UUID        NOT NULL REFERENCES drps.aplicacoes(id) ON DELETE CASCADE,
  setor_id                   UUID        NOT NULL REFERENCES drps.setores(id) ON DELETE CASCADE,
  gerado_em                  TIMESTAMPTZ NOT NULL DEFAULT now(),
  gerado_por                 UUID        REFERENCES core.usuarios(id) ON DELETE SET NULL,
  psicologo_output_completo  JSONB,
  psicologo_narrativa_aep    TEXT,
  psicologo_validado         BOOLEAN     NOT NULL DEFAULT false,
  psicologo_validado_em      TIMESTAMPTZ,
  psicologo_validado_por     UUID        REFERENCES core.usuarios(id) ON DELETE SET NULL,
  gestao_output_completo     JSONB,
  gestao_narrativa_relatorio TEXT,
  gestao_validado            BOOLEAN     NOT NULL DEFAULT false,
  gestao_validado_em         TIMESTAMPTZ,
  gestao_validado_por        UUID        REFERENCES core.usuarios(id) ON DELETE SET NULL,
  acoes_inventario           JSONB,
  status                     TEXT        NOT NULL DEFAULT 'rascunho'
                               CHECK (status IN ('rascunho', 'validado', 'incorporado')),
  incorporado_em             TIMESTAMPTZ,
  UNIQUE (aplicacao_id, setor_id)
);
