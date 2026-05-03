-- =============================================================================
--  SYNTHESIS Platform — Migration 004: RPC registrar_resposta
--
--  Substitui o INSERT direto via RLS por uma função SECURITY DEFINER.
--  Isso elimina a dependência de is_aplicacao_aberta() no WITH CHECK e
--  resolve o erro "new row violates row-level security policy" de forma
--  definitiva, independente do estado das migrations anteriores.
--
--  A função roda com os privilégios do owner (não como anon), valida tudo
--  server-side e insere a resposta diretamente em drps.respostas.
-- =============================================================================

BEGIN;

CREATE OR REPLACE FUNCTION drps.registrar_resposta(
  p_token      text,
  p_setor_id   uuid,
  p_cargo      text,
  p_versao     smallint,
  p_respostas  jsonb,
  p_metadata   jsonb DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = drps, core, public
AS $$
DECLARE
  v_aplicacao_id  uuid;
  v_status_coleta text;
BEGIN
  -- Resolve token → aplicação
  SELECT id, status_coleta
    INTO v_aplicacao_id, v_status_coleta
    FROM drps.aplicacoes
   WHERE link_publico_token = p_token;

  IF v_aplicacao_id IS NULL THEN
    RAISE EXCEPTION 'Link inválido ou aplicação não encontrada.'
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  -- Valida coleta aberta
  IF v_status_coleta <> 'aberta' THEN
    RAISE EXCEPTION 'Coleta encerrada (status_coleta=%). Resposta não aceita.', v_status_coleta
      USING ERRCODE = 'check_violation';
  END IF;

  -- Valida setor pertence à aplicação
  IF NOT EXISTS (
    SELECT 1 FROM drps.setores
     WHERE id = p_setor_id AND aplicacao_id = v_aplicacao_id
  ) THEN
    RAISE EXCEPTION 'Setor inválido para esta aplicação.'
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  -- Valida cargo
  IF char_length(p_cargo) < 1 OR char_length(p_cargo) > 80 THEN
    RAISE EXCEPTION 'Cargo inválido (mínimo 1, máximo 80 caracteres).'
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  -- Valida formato das respostas
  IF jsonb_typeof(p_respostas) <> 'object' THEN
    RAISE EXCEPTION 'Formato de respostas inválido.'
      USING ERRCODE = 'invalid_parameter_value';
  END IF;

  -- Insere (SECURITY DEFINER bypassa RLS)
  INSERT INTO drps.respostas (
    aplicacao_id, setor_id, cargo,
    versao_instrumento, respostas, metadata
  ) VALUES (
    v_aplicacao_id, p_setor_id, p_cargo,
    COALESCE(p_versao, 1), p_respostas, p_metadata
  );
END;
$$;

-- Libera execução para anon (formulário público)
GRANT EXECUTE ON FUNCTION drps.registrar_resposta(text, uuid, text, smallint, jsonb, jsonb)
  TO anon;

COMMIT;

-- =============================================================================
--  Verificação pós-execução:
--
--    SELECT proname, prosecdef
--      FROM pg_proc p
--      JOIN pg_namespace n ON n.oid = p.pronamespace
--     WHERE n.nspname = 'drps' AND proname = 'registrar_resposta';
--    -- prosecdef deve ser TRUE
--
--    SELECT grantee, privilege_type
--      FROM information_schema.routine_privileges
--     WHERE routine_schema = 'drps'
--       AND routine_name = 'registrar_resposta'
--       AND grantee = 'anon';
--    -- deve retornar 1 linha com privilege_type = EXECUTE
-- =============================================================================
