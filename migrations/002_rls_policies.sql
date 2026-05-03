-- =============================================================================
--  SYNTHESIS Platform — Migration 002: GRANTs + RLS Policies
--
--  Configura permissões para os roles do Supabase (anon, authenticated)
--  e ativa Row Level Security em todas as tabelas.
--
--  ATENÇÃO: depende da migration 001 já aplicada.
-- =============================================================================

BEGIN;

-- =============================================================================
--  1. SCHEMA + DEFAULT GRANTS
-- =============================================================================

-- Acesso aos schemas
GRANT USAGE ON SCHEMA core TO anon, authenticated;
GRANT USAGE ON SCHEMA drps TO anon, authenticated;

-- Default privileges p/ tabelas futuras nesses schemas
ALTER DEFAULT PRIVILEGES IN SCHEMA core
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA drps
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO authenticated;

-- =============================================================================
--  2. TABLE-LEVEL GRANTS
--     RLS filtra rows; GRANTs liberam ações no nível tabela/coluna.
-- =============================================================================

-- Authenticated: pode tudo (RLS decide quem é admin)
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA core TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA drps TO authenticated;

-- Anon: só o que o formulário público precisa
GRANT SELECT ON drps.topicos    TO anon;
GRANT SELECT ON drps.questoes   TO anon;
GRANT SELECT ON drps.aplicacoes TO anon;
GRANT SELECT ON drps.setores    TO anon;
GRANT INSERT ON drps.respostas  TO anon;

-- =============================================================================
--  3. HELPER FUNCTIONS
-- =============================================================================

-- core.is_admin() — true se o usuário autenticado tem role admin_synthesis ou psicologo.
-- SECURITY DEFINER bypassa RLS para evitar recursão na própria policy de core.usuarios.
CREATE OR REPLACE FUNCTION core.is_admin()
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = core, public AS $$
  SELECT EXISTS (
    SELECT 1
      FROM core.usuarios
     WHERE id = auth.uid()
       AND ativo = true
       AND role IN ('admin_synthesis', 'psicologo')
  );
$$;
GRANT EXECUTE ON FUNCTION core.is_admin() TO anon, authenticated;

-- drps.is_aplicacao_aberta() — usado pelo policy WITH CHECK do INSERT em respostas.
-- Bypassa RLS para validar (aplicacao_id, setor_id) sem precisar liberar leitura ao anon.
CREATE OR REPLACE FUNCTION drps.is_aplicacao_aberta(p_aplicacao_id uuid, p_setor_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = drps, public AS $$
  SELECT EXISTS (
    SELECT 1
      FROM drps.aplicacoes a
      JOIN drps.setores    s ON s.aplicacao_id = a.id
     WHERE a.id = p_aplicacao_id
       AND s.id = p_setor_id
       AND a.status_coleta = 'aberta'
  );
$$;
GRANT EXECUTE ON FUNCTION drps.is_aplicacao_aberta(uuid, uuid) TO anon, authenticated;

-- =============================================================================
--  4. REDEFINIR TRIGGER FUNCTIONS COM SECURITY DEFINER
--     Os triggers em drps.respostas leem/escrevem em drps.aplicacoes.
--     Sem SECURITY DEFINER, esses comandos rodam como anon e RLS bloqueia.
-- =============================================================================

CREATE OR REPLACE FUNCTION drps.fn_auto_encerrar_coleta()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = drps, public AS $$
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

CREATE OR REPLACE FUNCTION drps.fn_bloquear_resposta_coleta_fechada()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = drps, public AS $$
DECLARE
  v_status text;
BEGIN
  SELECT status_coleta INTO v_status
    FROM drps.aplicacoes
   WHERE id = NEW.aplicacao_id;

  IF v_status IS DISTINCT FROM 'aberta' THEN
    RAISE EXCEPTION 'Coleta encerrada (status_coleta=%); resposta não aceita.', COALESCE(v_status, 'inexistente')
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END $$;

-- =============================================================================
--  5. ENABLE ROW LEVEL SECURITY
-- =============================================================================

ALTER TABLE core.empresas                ENABLE ROW LEVEL SECURITY;
ALTER TABLE core.usuarios                ENABLE ROW LEVEL SECURITY;
ALTER TABLE core.empresa_usuarios        ENABLE ROW LEVEL SECURITY;
ALTER TABLE drps.topicos                 ENABLE ROW LEVEL SECURITY;
ALTER TABLE drps.questoes                ENABLE ROW LEVEL SECURITY;
ALTER TABLE drps.aplicacoes              ENABLE ROW LEVEL SECURITY;
ALTER TABLE drps.setores                 ENABLE ROW LEVEL SECURITY;
ALTER TABLE drps.respostas               ENABLE ROW LEVEL SECURITY;
ALTER TABLE drps.avaliacoes_probabilidade ENABLE ROW LEVEL SECURITY;
ALTER TABLE drps.planos_acao             ENABLE ROW LEVEL SECURITY;

-- =============================================================================
--  6. POLICIES POR TABELA
-- =============================================================================

-- ─── core.empresas: admin SYNTHESIS faz tudo ───────────────────────────────
CREATE POLICY empresas_admin_all ON core.empresas
  FOR ALL TO authenticated
  USING (core.is_admin())
  WITH CHECK (core.is_admin());

-- ─── core.usuarios: usuário lê o próprio; admin lê/escreve tudo ────────────
CREATE POLICY usuarios_self_or_admin_read ON core.usuarios
  FOR SELECT TO authenticated
  USING (id = auth.uid() OR core.is_admin());

CREATE POLICY usuarios_admin_insert ON core.usuarios
  FOR INSERT TO authenticated
  WITH CHECK (core.is_admin());

CREATE POLICY usuarios_admin_update ON core.usuarios
  FOR UPDATE TO authenticated
  USING (core.is_admin())
  WITH CHECK (core.is_admin());

CREATE POLICY usuarios_admin_delete ON core.usuarios
  FOR DELETE TO authenticated
  USING (core.is_admin());

-- ─── core.empresa_usuarios: admin only ─────────────────────────────────────
CREATE POLICY empresa_usuarios_admin_all ON core.empresa_usuarios
  FOR ALL TO authenticated
  USING (core.is_admin())
  WITH CHECK (core.is_admin());

-- ─── drps.topicos: leitura pública (formulário precisa); admin escreve ────
CREATE POLICY topicos_public_read ON drps.topicos
  FOR SELECT
  USING (true);

CREATE POLICY topicos_admin_insert ON drps.topicos
  FOR INSERT TO authenticated WITH CHECK (core.is_admin());

CREATE POLICY topicos_admin_update ON drps.topicos
  FOR UPDATE TO authenticated USING (core.is_admin()) WITH CHECK (core.is_admin());

CREATE POLICY topicos_admin_delete ON drps.topicos
  FOR DELETE TO authenticated USING (core.is_admin());

-- ─── drps.questoes: idem topicos ───────────────────────────────────────────
CREATE POLICY questoes_public_read ON drps.questoes
  FOR SELECT
  USING (true);

CREATE POLICY questoes_admin_insert ON drps.questoes
  FOR INSERT TO authenticated WITH CHECK (core.is_admin());

CREATE POLICY questoes_admin_update ON drps.questoes
  FOR UPDATE TO authenticated USING (core.is_admin()) WITH CHECK (core.is_admin());

CREATE POLICY questoes_admin_delete ON drps.questoes
  FOR DELETE TO authenticated USING (core.is_admin());

-- ─── drps.aplicacoes ───────────────────────────────────────────────────────
--   anon: SELECT apenas em rows com link público + coleta aberta.
--   ⚠ TRADE-OFF: anon pode listar/enumerar tokens via SELECT direto. Para
--   eliminar essa exposição, migrar o formulário para usar uma RPC SECURITY
--   DEFINER (drps.aplicacao_por_token) e revogar SELECT direto de anon.
--   Marcar como follow-up.
CREATE POLICY aplicacoes_anon_read_publica ON drps.aplicacoes
  FOR SELECT TO anon
  USING (
    link_publico_token IS NOT NULL
    AND status_coleta = 'aberta'
  );

CREATE POLICY aplicacoes_admin_all ON drps.aplicacoes
  FOR ALL TO authenticated
  USING (core.is_admin())
  WITH CHECK (core.is_admin());

-- ─── drps.setores ──────────────────────────────────────────────────────────
--   anon: SELECT setores cuja aplicação tem coleta aberta com link público.
CREATE POLICY setores_anon_read_publica ON drps.setores
  FOR SELECT TO anon
  USING (
    EXISTS (
      SELECT 1 FROM drps.aplicacoes a
       WHERE a.id = aplicacao_id
         AND a.link_publico_token IS NOT NULL
         AND a.status_coleta = 'aberta'
    )
  );

CREATE POLICY setores_admin_all ON drps.setores
  FOR ALL TO authenticated
  USING (core.is_admin())
  WITH CHECK (core.is_admin());

-- ─── drps.respostas ────────────────────────────────────────────────────────
--   anon: INSERT com validação de schema + helper SECURITY DEFINER.
--   admin: SELECT (visualizar respostas no painel).
--   Sem UPDATE/DELETE para qualquer role: respostas são imutáveis.
CREATE POLICY respostas_anon_insert ON drps.respostas
  FOR INSERT TO anon
  WITH CHECK (
    jsonb_typeof(respostas) = 'object'
    AND length(cargo) BETWEEN 1 AND 80
    AND drps.is_aplicacao_aberta(aplicacao_id, setor_id)
  );

CREATE POLICY respostas_admin_select ON drps.respostas
  FOR SELECT TO authenticated
  USING (core.is_admin());

-- ─── drps.avaliacoes_probabilidade: admin only ─────────────────────────────
CREATE POLICY avaliacoes_admin_all ON drps.avaliacoes_probabilidade
  FOR ALL TO authenticated
  USING (core.is_admin())
  WITH CHECK (core.is_admin());

-- ─── drps.planos_acao: admin only ──────────────────────────────────────────
CREATE POLICY planos_admin_all ON drps.planos_acao
  FOR ALL TO authenticated
  USING (core.is_admin())
  WITH CHECK (core.is_admin());

COMMIT;

-- =============================================================================
--  Verificação pós-execução (rodar manualmente):
--
--    -- Lista todas as policies criadas neste schema:
--    SELECT schemaname, tablename, policyname, cmd, roles
--      FROM pg_policies
--     WHERE schemaname IN ('core','drps')
--     ORDER BY schemaname, tablename, policyname;
--
--    -- Verifica RLS habilitado em todas as tabelas:
--    SELECT schemaname, tablename, rowsecurity
--      FROM pg_tables
--     WHERE schemaname IN ('core','drps')
--     ORDER BY schemaname, tablename;
--
--    -- Verifica que is_admin() é SECURITY DEFINER:
--    SELECT proname, prosecdef
--      FROM pg_proc p
--      JOIN pg_namespace n ON n.oid = p.pronamespace
--     WHERE n.nspname IN ('core','drps')
--       AND proname IN ('is_admin','is_aplicacao_aberta',
--                       'fn_auto_encerrar_coleta','fn_bloquear_resposta_coleta_fechada');
-- =============================================================================
