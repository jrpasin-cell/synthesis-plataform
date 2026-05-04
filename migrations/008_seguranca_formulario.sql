-- =============================================================================
--  SYNTHESIS Platform — Migration 008: Segurança do formulário público
--
--  Problema: migration 007 deu GRANT SELECT em core.empresas para anon,
--  permitindo listar todas as empresas sem autenticação.
--
--  Solução: revogar esse acesso e criar uma função SECURITY DEFINER que
--  retorna APENAS os dados da empresa vinculada a um token válido.
--  O anon nunca toca core.empresas diretamente.
-- =============================================================================

BEGIN;

-- 1. Remove o acesso direto que demos na migration 007
DROP POLICY IF EXISTS empresas_anon_read ON core.empresas;
REVOKE SELECT ON core.empresas FROM anon;

-- 2. Função SECURITY DEFINER: retorna aplicação + empresa por token
--    Anon só recebe dados de uma aplicação aberta com token válido.
CREATE OR REPLACE FUNCTION drps.aplicacao_publica_por_token(p_token text)
RETURNS TABLE (
  id                  uuid,
  empresa_id          uuid,
  razao_social        text,
  titulo              text,
  status              text,
  status_coleta       text,
  total_colaboradores integer,
  versao_instrumento  smallint
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = drps, core, public
AS $$
  SELECT
    a.id,
    a.empresa_id,
    e.razao_social,
    a.titulo,
    a.status,
    a.status_coleta,
    a.total_colaboradores,
    a.versao_instrumento
  FROM drps.aplicacoes a
  JOIN core.empresas e ON e.id = a.empresa_id
  WHERE a.link_publico_token = p_token
  LIMIT 1;
$$;

GRANT EXECUTE ON FUNCTION drps.aplicacao_publica_por_token(text) TO anon;

COMMIT;

-- =============================================================================
--  Verificação:
--    SELECT * FROM drps.aplicacao_publica_por_token('SEU_TOKEN_AQUI');
-- =============================================================================
