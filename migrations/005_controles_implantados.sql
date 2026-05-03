-- =============================================================================
--  SYNTHESIS Platform — Migration 005: Controles Implantados
--
--  Registra quais controles e processos psicossociais já estão implantados
--  na empresa avaliada, por aplicação DRPS.
--  Usado para: evitar planos de ação duplicados, listar no relatório e
--  sinalizar divergências (controle declarado + risco alto = revisar eficácia).
-- =============================================================================

BEGIN;

CREATE TABLE drps.controles_implantados (
  id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  aplicacao_id    uuid        NOT NULL REFERENCES drps.aplicacoes(id) ON DELETE CASCADE,
  controle_codigo varchar(60) NOT NULL,
  observacao      text,
  registrado_por  uuid        NOT NULL REFERENCES core.usuarios(id) ON DELETE RESTRICT,
  registrado_em   timestamptz NOT NULL DEFAULT NOW(),
  UNIQUE (aplicacao_id, controle_codigo)
);

CREATE INDEX controles_aplicacao_idx ON drps.controles_implantados(aplicacao_id);

-- RLS
ALTER TABLE drps.controles_implantados ENABLE ROW LEVEL SECURITY;

CREATE POLICY controles_admin_all ON drps.controles_implantados
  FOR ALL TO authenticated
  USING (core.is_admin())
  WITH CHECK (core.is_admin());

-- Grant para authenticated (RLS filtra)
GRANT SELECT, INSERT, UPDATE, DELETE ON drps.controles_implantados TO authenticated;

COMMIT;

-- =============================================================================
--  Verificação:
--    SELECT tablename, rowsecurity FROM pg_tables
--     WHERE schemaname = 'drps' AND tablename = 'controles_implantados';
-- =============================================================================
