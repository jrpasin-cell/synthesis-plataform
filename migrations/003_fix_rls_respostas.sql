-- =============================================================================
--  SYNTHESIS Platform — Migration 003: Fix RLS INSERT em drps.respostas
--
--  Erro original: "new row violates row-level security policy for table 'respostas'"
--
--  Causas corrigidas:
--
--  1. Ambiguidade de nome no WITH CHECK: `jsonb_typeof(respostas)` usa o mesmo
--     identificador do nome da tabela (drps.respostas). Em certas versões do
--     PostgreSQL/PostgREST o predicado avalia false mesmo com dados válidos.
--     Removido do RLS — já enforçado pelo CHECK constraint da tabela (001).
--
--  2. GRANT por coluna ausente: PostgREST exige GRANT explícito de coluna para
--     role anon quando RLS está ativo com INSERT policy. Sem isso o insert é
--     bloqueado antes de chegar à policy.
--
--  3. Triggers com SECURITY DEFINER: os triggers fn_auto_encerrar_coleta e
--     fn_bloquear_resposta_coleta_fechada leem/escrevem em drps.aplicacoes.
--     Sem SECURITY DEFINER rodam como anon e RLS bloqueia. Recriados aqui
--     para garantir o estado correto mesmo se 002 não foi aplicada completa.
-- =============================================================================

BEGIN;

-- =============================================================================
--  1. GRANT explícito por coluna para o role anon
-- =============================================================================
GRANT INSERT ON drps.respostas TO anon;

GRANT INSERT (
  aplicacao_id,
  setor_id,
  cargo,
  versao_instrumento,
  respostas,
  metadata
) ON drps.respostas TO anon;

-- =============================================================================
--  2. Recria a policy sem a referência ambígua
-- =============================================================================
DROP POLICY IF EXISTS respostas_anon_insert ON drps.respostas;

CREATE POLICY respostas_anon_insert ON drps.respostas
  FOR INSERT TO anon
  WITH CHECK (
    char_length(cargo) BETWEEN 1 AND 80
    AND drps.is_aplicacao_aberta(aplicacao_id, setor_id)
  );

-- =============================================================================
--  3. Garante SECURITY DEFINER nos triggers que tocam drps.aplicacoes
-- =============================================================================

-- Trigger: auto-encerramento quando total de respostas é atingido
CREATE OR REPLACE FUNCTION drps.fn_auto_encerrar_coleta()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = drps, public
AS $$
DECLARE
  v_total  integer;
  v_status text;
  v_count  integer;
BEGIN
  SELECT total_colaboradores, status_coleta
    INTO v_total, v_status
    FROM drps.aplicacoes
   WHERE id = NEW.aplicacao_id;

  IF v_total IS NULL OR v_status <> 'aberta' THEN
    RETURN NEW;
  END IF;

  SELECT COUNT(*) INTO v_count
    FROM drps.respostas
   WHERE aplicacao_id = NEW.aplicacao_id;

  IF v_count >= v_total THEN
    UPDATE drps.aplicacoes
       SET status_coleta    = 'encerrada_automatico',
           data_fim_coleta  = COALESCE(data_fim_coleta, CURRENT_DATE),
           data_finalizacao = COALESCE(data_finalizacao, NOW())
     WHERE id = NEW.aplicacao_id
       AND status_coleta = 'aberta';
  END IF;

  RETURN NEW;
END $$;

-- Trigger: bloqueia INSERT se a coleta não estiver aberta
CREATE OR REPLACE FUNCTION drps.fn_bloquear_resposta_coleta_fechada()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = drps, public
AS $$
DECLARE
  v_status text;
BEGIN
  SELECT status_coleta INTO v_status
    FROM drps.aplicacoes
   WHERE id = NEW.aplicacao_id;

  IF v_status IS DISTINCT FROM 'aberta' THEN
    RAISE EXCEPTION 'Coleta encerrada (status_coleta=%); resposta não aceita.',
      COALESCE(v_status, 'inexistente')
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END $$;

COMMIT;

-- =============================================================================
--  Verificação pós-execução (rodar manualmente no SQL Editor):
--
--  -- 1. Policy recriada corretamente:
--  SELECT policyname, cmd, roles, with_check
--    FROM pg_policies
--   WHERE schemaname = 'drps' AND tablename = 'respostas';
--
--  -- 2. GRANTs por coluna para anon:
--  SELECT grantee, column_name, privilege_type
--    FROM information_schema.column_privileges
--   WHERE table_schema = 'drps' AND table_name = 'respostas'
--     AND grantee = 'anon'
--   ORDER BY column_name;
--
--  -- 3. Triggers são SECURITY DEFINER:
--  SELECT proname, prosecdef
--    FROM pg_proc p
--    JOIN pg_namespace n ON n.oid = p.pronamespace
--   WHERE n.nspname = 'drps'
--     AND proname IN (
--       'fn_auto_encerrar_coleta',
--       'fn_bloquear_resposta_coleta_fechada',
--       'is_aplicacao_aberta'
--     );
--  -- prosecdef deve ser TRUE para todas.
-- =============================================================================
