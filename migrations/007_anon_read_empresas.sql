-- =============================================================================
--  SYNTHESIS Platform — Migration 007: Leitura de empresas para anon
--
--  O formulário público (anon) precisa ler core.empresas para exibir a
--  razão social no cabeçalho. Faltavam o GRANT e a RLS policy para anon.
-- =============================================================================

BEGIN;

-- Grant de leitura para anon
GRANT SELECT ON core.empresas TO anon;

-- RLS policy: anon lê apenas empresas ativas
CREATE POLICY empresas_anon_read ON core.empresas
  FOR SELECT TO anon
  USING (status = 'ativa');

COMMIT;
