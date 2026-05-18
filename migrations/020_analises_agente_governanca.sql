-- 020_analises_agente_governanca.sql
-- Adiciona campos de governança a drps.analises_agente.
-- Remove constraint UNIQUE (aplicacao_id, setor_id) — substituída por índice parcial WHERE ativa = true.
-- Decisão arquitetural 2026-05-18: INSERT por execução (não upsert); histórico vive na própria tabela.

-- Campo: controla qual análise está vigente por setor/aplicacao
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS ativa BOOLEAN NOT NULL DEFAULT true;

-- Campo: rastreabilidade do prompt usado na geração
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS versao_prompt TEXT NOT NULL DEFAULT 'v1.0';

-- Campo: status granular de revisão (separado do campo status de incorporação)
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS status_validacao TEXT NOT NULL DEFAULT 'pendente'
    CHECK (status_validacao IN ('pendente', 'aprovado', 'editado', 'rejeitado'));

-- Campo: código de rejeição (taxonomia em learning-governance.md seção 7)
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS codigo_rejeicao TEXT
    CHECK (codigo_rejeicao IN (
      'LINGUAGEM_CLINICA', 'INDIVIDUALIZACAO', 'PRESCRICAO_EXCESSIVA',
      'INCONSISTENCIA_DADOS', 'EAD_COMO_PRINCIPAL', 'PROPORCAO_INCORRETA',
      'QUALIDADE_INSUFICIENTE', 'OUTRO'
    ));

-- Campos: outputs validados (originais são imutáveis — edições da Dra. Cláudia vão aqui)
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS output_psicologia_validado JSONB;

ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS output_gestao_validado JSONB;

-- Campo: justificativa de edição ou rejeição
ALTER TABLE drps.analises_agente
  ADD COLUMN IF NOT EXISTS justificativa_validacao TEXT;

-- Remover constraint UNIQUE antiga (bloqueia múltiplos registros por setor/aplicacao)
ALTER TABLE drps.analises_agente
  DROP CONSTRAINT IF EXISTS analises_agente_aplicacao_id_setor_id_key;

-- Garantia de unicidade: somente uma análise ativa por setor/aplicacao
CREATE UNIQUE INDEX IF NOT EXISTS idx_analises_agente_ativa_unica
  ON drps.analises_agente (aplicacao_id, setor_id)
  WHERE ativa = true;

-- Setar registros existentes como ativa = true
UPDATE drps.analises_agente
  SET ativa = true
  WHERE ativa IS DISTINCT FROM true;

-- Migração de status_validacao baseada nos booleanos existentes
UPDATE drps.analises_agente
  SET status_validacao = CASE
    WHEN psicologo_validado = true AND gestao_validado = true THEN 'aprovado'
    ELSE 'pendente'
  END
  WHERE status_validacao = 'pendente';
