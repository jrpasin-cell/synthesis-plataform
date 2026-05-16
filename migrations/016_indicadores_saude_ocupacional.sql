-- =============================================================================
--  SYNTHESIS Platform — Migration 016: Indicadores de Saúde Ocupacional
--
--  Cria tabela para os 5 blocos de indicadores eSocial por setor/aplicação.
--  Alimenta os Agentes de IA e o Inventário de Riscos GRO.
--
--  Blocos:
--    1 — Afastamentos previdenciários (CID F)
--    2 — Atestados médicos recorrentes
--    3 — CAT — Comunicação de Acidente de Trabalho
--    4 — Monitoramento biológico / PCMSO
--    5 — Coerência com S-2240
-- =============================================================================

BEGIN;

CREATE TABLE drps.indicadores_saude_ocupacional (
  id                    uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  aplicacao_id          uuid        NOT NULL REFERENCES drps.aplicacoes(id) ON DELETE CASCADE,
  setor_id              uuid        NOT NULL REFERENCES drps.setores(id)    ON DELETE CASCADE,

  -- Bloco 1: Afastamentos previdenciários
  b1_quantidade         smallint,
  b1_cid10              text,
  b1_registro_s2210     boolean,
  b1_observacao         text,

  -- Bloco 2: Atestados médicos recorrentes
  b2_cid_predominante   text,
  b2_padrao             text    CHECK (b2_padrao IN ('individual','grupo','setorial')),
  b2_quantidade         smallint,
  b2_observacao         text,

  -- Bloco 3: CAT — Comunicação de Acidente de Trabalho
  b3_quantidade         smallint,
  b3_natureza           text    CHECK (b3_natureza IN ('acidente_fisico','doenca_ocupacional','transtorno_mental')),
  b3_s2210_enviado      boolean,
  b3_observacao         text,

  -- Bloco 4: Monitoramento biológico / PCMSO
  b4_pcmso_atualizado   boolean,
  b4_s2220_enviado      boolean,
  b4_observacao         text,

  -- Bloco 5: Coerência com S-2240
  b5_coerente_s2240     boolean,
  b5_divergencias       text,
  b5_observacao         text,

  -- Análise de coerência geral (campo livre do avaliador)
  observacao_avaliador  text,

  -- Controle
  atualizada_por        uuid        REFERENCES core.usuarios(id) ON DELETE SET NULL,
  atualizada_em         timestamptz NOT NULL DEFAULT NOW(),

  UNIQUE (aplicacao_id, setor_id)
);

CREATE INDEX iso_aplicacao_idx ON drps.indicadores_saude_ocupacional(aplicacao_id);
CREATE INDEX iso_setor_idx     ON drps.indicadores_saude_ocupacional(setor_id);

-- RLS
ALTER TABLE drps.indicadores_saude_ocupacional ENABLE ROW LEVEL SECURITY;

CREATE POLICY iso_admin ON drps.indicadores_saude_ocupacional
  FOR ALL TO authenticated
  USING (core.is_admin()) WITH CHECK (core.is_admin());

GRANT SELECT, INSERT, UPDATE, DELETE ON drps.indicadores_saude_ocupacional TO authenticated;

COMMIT;

-- =============================================================================
--  Verificação pós-execução:
--    SELECT tablename, rowsecurity FROM pg_tables
--     WHERE schemaname = 'drps' AND tablename = 'indicadores_saude_ocupacional';
--    -- Esperado: tablename = indicadores_saude_ocupacional, rowsecurity = true
-- =============================================================================
