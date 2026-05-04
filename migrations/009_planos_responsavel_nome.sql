-- =============================================================================
--  SYNTHESIS Platform — Migration 009: Campo responsavel_nome em planos_acao
--
--  O responsável pelo plano é um colaborador da empresa cliente, não um
--  usuário cadastrado na plataforma Synthesis. Adicionamos campo texto livre.
-- =============================================================================

BEGIN;
ALTER TABLE drps.planos_acao ADD COLUMN IF NOT EXISTS responsavel_nome text;
COMMIT;
