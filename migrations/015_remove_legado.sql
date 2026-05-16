-- =============================================================================
--  SYNTHESIS Platform — Migration 015: Remoção do Legado
--
--  Remove o banco de inteligência hardcoded (011) e a tabela controles_implantados (005).
--  Sugestões de ações passam exclusivamente pelos Agentes de IA.
--
--  ATENÇÃO: executar com backup confirmado do banco Supabase.
--
--  Tabelas removidas:
--    drps.controle_acao_relacao   — 142 relações hardcoded controle × ação
--    drps.acoes_sugeridas         — banco de ações genéricas por tópico
--    drps.controles_implantados   — tabela legada (substituída por empresa_controles)
--    drps.planos_acao             — será refeita com novo modelo após escopo da Dra. Cláudia
--
--  Função removida:
--    drps.fn_recomendacoes_inteligentes — lógica hardcoded substituída pelos agentes
--
--  Mantidos (não remover):
--    drps.controles_catalogo  — catálogo de 23 controles (referência)
--    drps.empresa_controles   — controles implantados por aplicação (tabela normalizada)
-- =============================================================================

BEGIN;

-- Dependente de controles_catalogo e acoes_sugeridas
DROP TABLE IF EXISTS drps.controle_acao_relacao CASCADE;

-- Dependente de topicos
DROP TABLE IF EXISTS drps.acoes_sugeridas CASCADE;

-- Legado da migration 005 — substituída por empresa_controles (011)
DROP TABLE IF EXISTS drps.controles_implantados CASCADE;

-- Será refeita com novo modelo após definição da Dra. Cláudia Scheneider
DROP TABLE IF EXISTS drps.planos_acao CASCADE;

-- Função hardcoded — lógica substituída pelos agentes de IA
DROP FUNCTION IF EXISTS drps.fn_recomendacoes_inteligentes(uuid) CASCADE;

COMMIT;

-- =============================================================================
--  Verificação pós-execução (rodar manualmente após o COMMIT):
--    SELECT tablename FROM pg_tables WHERE schemaname = 'drps' ORDER BY tablename;
--    -- Não devem aparecer: controle_acao_relacao, acoes_sugeridas, controles_implantados, planos_acao
--    -- Devem aparecer: controles_catalogo, empresa_controles
-- =============================================================================
