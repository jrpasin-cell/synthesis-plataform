-- =============================================================================
--  SYNTHESIS Platform — Migration 010: Caracterizações por Setor
--
--  Armazena a caracterização dos processos/ambientes de trabalho e das
--  atividades realizadas pelos trabalhadores, por aplicação e setor.
--  Alimenta as seções correspondentes do Inventário de Riscos (NR-1/PGR).
-- =============================================================================

BEGIN;

CREATE TABLE drps.caracterizacoes_setor (
  id                    uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  aplicacao_id          uuid        NOT NULL REFERENCES drps.aplicacoes(id) ON DELETE CASCADE,
  setor_id              uuid        NOT NULL REFERENCES drps.setores(id)    ON DELETE CASCADE,
  processos_ambientes   text,
  atividades            text,
  atualizada_por        uuid        REFERENCES core.usuarios(id) ON DELETE SET NULL,
  atualizada_em         timestamptz NOT NULL DEFAULT NOW(),
  UNIQUE (aplicacao_id, setor_id)
);

CREATE INDEX caract_setor_aplicacao_idx ON drps.caracterizacoes_setor(aplicacao_id);

-- RLS
ALTER TABLE drps.caracterizacoes_setor ENABLE ROW LEVEL SECURITY;

CREATE POLICY caract_setor_admin_all ON drps.caracterizacoes_setor
  FOR ALL TO authenticated
  USING (core.is_admin())
  WITH CHECK (core.is_admin());

GRANT SELECT, INSERT, UPDATE, DELETE ON drps.caracterizacoes_setor TO authenticated;

COMMIT;

-- =============================================================================
--  Verificação:
--    SELECT tablename, rowsecurity FROM pg_tables
--     WHERE schemaname = 'drps' AND tablename = 'caracterizacoes_setor';
-- =============================================================================
