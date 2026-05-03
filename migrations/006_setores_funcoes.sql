-- =============================================================================
--  SYNTHESIS Platform — Migration 006: Funções por Setor
--
--  Adiciona coluna `funcoes` em drps.setores para registrar os cargos/funções
--  existentes em cada setor. Aparece na aba Análise e Avaliação (GRO/NR-1).
-- =============================================================================

BEGIN;
ALTER TABLE drps.setores ADD COLUMN IF NOT EXISTS funcoes text;
COMMIT;
