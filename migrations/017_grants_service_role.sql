-- 017_grants_service_role.sql
-- Formaliza os GRANTs de service_role aplicados manualmente durante Fase 1 (Spec Teste 1).
-- Sem este arquivo, um redeploy ou restauração do banco removeria os GRANTs
-- e a Edge Function falharia com "permission denied for schema drps".

GRANT USAGE ON SCHEMA drps TO service_role;
GRANT ALL ON ALL TABLES IN SCHEMA drps TO service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA drps TO service_role;

GRANT USAGE ON SCHEMA core TO service_role;
GRANT ALL ON ALL TABLES IN SCHEMA core TO service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA core TO service_role;
