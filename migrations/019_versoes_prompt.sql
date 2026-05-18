-- 019_versoes_prompt.sql
-- Cria drps.versoes_prompt para versionamento controlado dos prompts dos agentes.
-- Seed: v1.0 para psicologia e gestão (prompt hardcoded em agente-psicossocial, commit cbeef77).

CREATE TABLE IF NOT EXISTS drps.versoes_prompt (
  id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  versao      TEXT        NOT NULL,
  tipo_agente TEXT        NOT NULL CHECK (tipo_agente IN ('psicologia', 'gestao')),
  modelo_ia   TEXT        NOT NULL,
  ativa       BOOLEAN     NOT NULL DEFAULT true,
  notas       TEXT,
  criada_em   TIMESTAMPTZ NOT NULL DEFAULT now(),
  criada_por  UUID        REFERENCES core.usuarios(id) ON DELETE SET NULL,
  UNIQUE (versao, tipo_agente)
);

GRANT ALL ON drps.versoes_prompt TO service_role;

INSERT INTO drps.versoes_prompt (versao, tipo_agente, modelo_ia, notas)
VALUES
  ('v1.0', 'psicologia', 'claude-sonnet-4-5',
   'Versão inicial — prompt hardcoded em agente-psicossocial index.ts commit cbeef77 (2026-05-17)'),
  ('v1.0', 'gestao',     'claude-sonnet-4-5',
   'Versão inicial — prompt hardcoded em agente-psicossocial index.ts commit cbeef77 (2026-05-17)')
ON CONFLICT (versao, tipo_agente) DO NOTHING;
