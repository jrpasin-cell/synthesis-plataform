-- =============================================================================
--  SYNTHESIS Platform — Migration 012: Seed Ações Grupo A
--
--  Incorpora 13 ações validadas ao banco de inteligência organizacional.
--  Fonte: boas práticas de segurança emocional e psicologia organizacional
--
--  Estrutura:
--  1. Adiciona colunas nome e codigo em drps.acoes_sugeridas
--  2. Substitui UNIQUE (topico_id, tipo) por (topico_id, tipo, nome)
--     para permitir múltiplas ações por tópico/tipo
--  3. Insere as 13 ações (gera ~31 linhas via tópicos múltiplos)
-- =============================================================================

-- =============================================================================
--  1. SCHEMA — colunas nome e codigo
-- =============================================================================

ALTER TABLE drps.acoes_sugeridas
  ADD COLUMN IF NOT EXISTS nome  text        NOT NULL DEFAULT 'geral',
  ADD COLUMN IF NOT EXISTS codigo varchar(10);

-- =============================================================================
--  2. UNIQUE — substitui (topico_id, tipo) por (topico_id, tipo, nome)
-- =============================================================================

ALTER TABLE drps.acoes_sugeridas
  DROP CONSTRAINT IF EXISTS acoes_sugeridas_topico_id_tipo_key;

DO $do$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'acoes_sugeridas_topico_tipo_nome_key'
      AND table_schema = 'drps'
  ) THEN
    ALTER TABLE drps.acoes_sugeridas
      ADD CONSTRAINT acoes_sugeridas_topico_tipo_nome_key
      UNIQUE (topico_id, tipo, nome);
  END IF;
END
$do$;

-- =============================================================================
--  3. SEED — Ações Grupo A
--
--  Mapeamento de programas (P-codes):
--    P01 = Apoio Psicologico
--    P02 = Gestao do Estresse e Prevencao ao Burnout
--    P03 = Comunicacao Assertiva
--    P04 = Avaliacao Psicologica
--    P05 = Inteligencia Emocional para Lideres
--    P07 = Formacao de Multiplicadores da Cultura do Cuidado
--    P08 = Prevencao e Manejo da Ansiedade
--    P09 = Equilibrio Vida-Trabalho
--    P10 = Treinamento para RH na NR-01
--    P11 = Saude Mental e Clima Organizacional
-- =============================================================================

-- 01 — T08 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Percepcao de risco e seguranca emocional', '01',
  jsonb_build_array('Saude Mental e Clima Organizacional','Avaliacao Psicologica'),
  jsonb_build_array(
    'Treinamento para identificacao de fatores de risco emocional por setor',
    'Implantacao de rotina de checagem emocional antes de tarefas criticas'
  ),
  'Realizar treinamento semestral com foco comportamental; incluir checklist emocional no inicio do turno',
  jsonb_build_array('Reducao de incidentes por falha de percepcao','Adesao ao treinamento')
FROM drps.topicos WHERE codigo='T08' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 02 — T10 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Fadiga mental e impacto na seguranca', '02',
  jsonb_build_array('Gestao do Estresse e Prevencao ao Burnout','Equilibrio Vida-Trabalho'),
  jsonb_build_array(
    'Treinamento sobre esgotamento mental e aumento de erros operacionais',
    'Implantacao de politica de pausas obrigatorias em jornadas extensas'
  ),
  'Mapear setores com maior jornada; treinar gestores para identificar sinais de fadiga; criar politica de pausa minima por turno',
  jsonb_build_array('Reducao de erros operacionais','Indice de fadiga percebida por setor')
FROM drps.topicos WHERE codigo='T10' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 05 — T10 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Gestao do estresse para reduzir acidentes', '05',
  jsonb_build_array('Gestao do Estresse e Prevencao ao Burnout','Prevencao e Manejo da Ansiedade'),
  jsonb_build_array(
    'Treinamento com estrategias para lidar com pressao sem comprometer seguranca',
    'Criacao de protocolo de gestao de picos de demanda com suporte emocional'
  ),
  'Identificar periodos de pico por setor; implantar suporte psicologico preventivo nesses momentos',
  jsonb_build_array('Indice de estresse percebido','Numero de acidentes por setor')
FROM drps.topicos WHERE codigo='T10' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 12 — T10 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Tomada de decisao sob pressao', '12',
  jsonb_build_array('Comunicacao Assertiva','Gestao do Estresse e Prevencao ao Burnout'),
  jsonb_build_array(
    'Treinamento para manter julgamento claro em situacoes de estresse extremo',
    'Simulacoes de cenarios criticos com analise comportamental pos-simulacao'
  ),
  'Realizar simulacoes semestrais com equipes operacionais; incluir debriefing emocional apos cada simulacao',
  jsonb_build_array('Qualidade das decisoes em situacao de crise','Tempo de resposta em emergencias')
FROM drps.topicos WHERE codigo='T10' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 12 — T10 / interventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'interventiva', 'alto_critico',
  'Tomada de decisao sob pressao', '12',
  jsonb_build_array('Comunicacao Assertiva','Gestao do Estresse e Prevencao ao Burnout'),
  jsonb_build_array(
    'Treinamento para manter julgamento claro em situacoes de estresse extremo',
    'Simulacoes de cenarios criticos com analise comportamental pos-simulacao'
  ),
  'Realizar simulacoes semestrais com equipes operacionais; incluir debriefing emocional apos cada simulacao',
  jsonb_build_array('Qualidade das decisoes em situacao de crise','Tempo de resposta em emergencias')
FROM drps.topicos WHERE codigo='T10' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 12 — T08 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Tomada de decisao sob pressao', '12',
  jsonb_build_array('Comunicacao Assertiva','Gestao do Estresse e Prevencao ao Burnout'),
  jsonb_build_array(
    'Treinamento para manter julgamento claro em situacoes de estresse extremo',
    'Simulacoes de cenarios criticos com analise comportamental pos-simulacao'
  ),
  'Realizar simulacoes semestrais com equipes operacionais; incluir debriefing emocional apos cada simulacao',
  jsonb_build_array('Qualidade das decisoes em situacao de crise','Tempo de resposta em emergencias')
FROM drps.topicos WHERE codigo='T08' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 12 — T08 / interventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'interventiva', 'alto_critico',
  'Tomada de decisao sob pressao', '12',
  jsonb_build_array('Comunicacao Assertiva','Gestao do Estresse e Prevencao ao Burnout'),
  jsonb_build_array(
    'Treinamento para manter julgamento claro em situacoes de estresse extremo',
    'Simulacoes de cenarios criticos com analise comportamental pos-simulacao'
  ),
  'Realizar simulacoes semestrais com equipes operacionais; incluir debriefing emocional apos cada simulacao',
  jsonb_build_array('Qualidade das decisoes em situacao de crise','Tempo de resposta em emergencias')
FROM drps.topicos WHERE codigo='T08' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 13 — T08 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Prevencao do erro humano', '13',
  jsonb_build_array('Inteligencia Emocional para Lideres','Saude Mental e Clima Organizacional'),
  jsonb_build_array(
    'Mapeamento de causas emocionais e cognitivas por tras de falhas operacionais',
    'Implantacao de registro de quase-acidentes com analise psicossocial'
  ),
  'Criar cultura do erro como aprendizado; mapear falhas recorrentes e investigar causas emocionais; implantar registro anonimo de quase-acidentes',
  jsonb_build_array('Taxa de erros operacionais','Numero de quase-acidentes registrados')
FROM drps.topicos WHERE codigo='T08' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 13 — T10 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Prevencao do erro humano', '13',
  jsonb_build_array('Inteligencia Emocional para Lideres','Saude Mental e Clima Organizacional'),
  jsonb_build_array(
    'Mapeamento de causas emocionais e cognitivas por tras de falhas operacionais',
    'Implantacao de registro de quase-acidentes com analise psicossocial'
  ),
  'Criar cultura do erro como aprendizado; mapear falhas recorrentes e investigar causas emocionais; implantar registro anonimo de quase-acidentes',
  jsonb_build_array('Taxa de erros operacionais','Numero de quase-acidentes registrados')
FROM drps.topicos WHERE codigo='T10' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 16 — TODOS OS TOPICOS / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Multiplicadores da cultura do cuidado', '16',
  jsonb_build_array('Saude Mental e Clima Organizacional','Formacao de Multiplicadores da Cultura do Cuidado'),
  jsonb_build_array(
    'Selecao e capacitacao de colaboradores como promotores internos de saude e seguranca',
    'Criacao de rede de multiplicadores com reunioes mensais e canal direto com RH'
  ),
  'Selecionar 1 multiplicador por setor; capacitar com programa SYNTHESIS; realizar encontros mensais para troca de experiencias',
  jsonb_build_array('Numero de multiplicadores ativos','Engajamento nas acoes de saude','Melhora do clima organizacional')
FROM drps.topicos WHERE versao_instrumento=1 AND ativo=true
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 17 — T02 / interventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'interventiva', 'alto_critico',
  'Intervencoes breves em equipes com alto afastamento', '17',
  jsonb_build_array('Apoio Psicologico','Formacao de Multiplicadores da Cultura do Cuidado'),
  jsonb_build_array(
    'Acoes rapidas para mapear causas emocionais de afastamentos e reorganizar rotinas',
    'Implantacao de protocolo de acolhimento para colaboradores em retorno de afastamento'
  ),
  'Identificar setores com maior taxa de afastamento; realizar rodas de conversa; implantar protocolo de retorno gradual ao trabalho',
  jsonb_build_array('Taxa de afastamentos por setor','Tempo medio de retorno ao trabalho')
FROM drps.topicos WHERE codigo='T02' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 22 — T12 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Comunicacao de risco para lideres', '22',
  jsonb_build_array('Comunicacao Assertiva','Treinamento para RH na NR-01'),
  jsonb_build_array(
    'Treinamento de lideres para comunicar riscos com clareza sem gerar panico',
    'Elaboracao de protocolo de comunicacao de risco por nivel de urgencia'
  ),
  'Capacitar lideres em comunicacao de crise; criar cartilha de comunicacao de risco por setor; testar via simulacao',
  jsonb_build_array('Clareza da comunicacao percebida','Adesao as orientacoes de seguranca')
FROM drps.topicos WHERE codigo='T12' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 23 — T02 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Reconhecendo sinais de exaustao em colegas', '23',
  jsonb_build_array('Saude Mental e Clima Organizacional','Apoio Psicologico'),
  jsonb_build_array(
    'Capacitar colaboradores para identificar sinais de exaustao e sofrimento em colegas',
    'Criar fluxo de acolhimento e encaminhamento para suporte psicologico'
  ),
  'Incluir modulo de reconhecimento de exaustao no treinamento de multiplicadores; divulgar canal de escuta como recurso de apoio',
  jsonb_build_array('Numero de acionamentos precoces do Canal de Escuta','Reducao de afastamentos por burnout')
FROM drps.topicos WHERE codigo='T02' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 44 — T08 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Gestao emocional em situacoes de emergencia', '44',
  jsonb_build_array('Gestao do Estresse e Prevencao ao Burnout','Prevencao e Manejo da Ansiedade'),
  jsonb_build_array(
    'Preparar colaboradores para agir com equilibrio emocional em emergencias',
    'Incluir componente emocional nos simulados de emergencia existentes'
  ),
  'Integrar gestao emocional aos treinamentos de seguranca existentes; realizar simulacoes com debriefing psicologico obrigatorio',
  jsonb_build_array('Tempo de resposta em emergencias','Comportamento observado em simulacoes')
FROM drps.topicos WHERE codigo='T08' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 44 — T08 / interventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'interventiva', 'alto_critico',
  'Gestao emocional em situacoes de emergencia', '44',
  jsonb_build_array('Gestao do Estresse e Prevencao ao Burnout','Prevencao e Manejo da Ansiedade'),
  jsonb_build_array(
    'Preparar colaboradores para agir com equilibrio emocional em emergencias',
    'Incluir componente emocional nos simulados de emergencia existentes'
  ),
  'Integrar gestao emocional aos treinamentos de seguranca existentes; realizar simulacoes com debriefing psicologico obrigatorio',
  jsonb_build_array('Tempo de resposta em emergencias','Comportamento observado em simulacoes')
FROM drps.topicos WHERE codigo='T08' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 45 — T08 / interventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'interventiva', 'alto_critico',
  'Primeiros socorros psicologicos', '45',
  jsonb_build_array('Apoio Psicologico','Inteligencia Emocional para Lideres'),
  jsonb_build_array(
    'Implantacao de protocolo de acolhimento emocional imediato pos-incidente',
    'Capacitar equipe de RH e lideres para primeiros socorros psicologicos'
  ),
  'Acionar Dra. Claudia Scheneider para conducao do protocolo; acompanhar colaboradores afetados por minimo 30 dias; registrar evolucao na plataforma',
  jsonb_build_array('Adesao ao protocolo pos-evento','Retorno ao trabalho sem sequelas em 30 dias')
FROM drps.topicos WHERE codigo='T08' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 46 — T10 / preventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'preventiva', 'baixo_medio',
  'Prevencao do absenteismo por adoecimento emocional', '46',
  jsonb_build_array('Gestao do Estresse e Prevencao ao Burnout','Formacao de Multiplicadores da Cultura do Cuidado'),
  jsonb_build_array(
    'Programa de identificacao precoce de sinais de adoecimento emocional antes do afastamento',
    'Criacao de fluxo de escuta e intervencao leve antes do afastamento formal'
  ),
  'Monitorar indicadores de absenteismo mensalmente por setor; acionar escuta ativa quando sinal de alerta aparecer; oferecer suporte antes do afastamento',
  jsonb_build_array('Taxa de absenteismo por setor','Reducao de afastamentos por CID F')
FROM drps.topicos WHERE codigo='T10' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 53 — T08 / interventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'interventiva', 'alto_critico',
  'Prevencao do suicidio no ambiente de trabalho', '53',
  jsonb_build_array('Apoio Psicologico','Inteligencia Emocional para Lideres'),
  jsonb_build_array(
    'Treinamento de lideres e RH para identificar sinais de risco e acionar suporte imediato',
    'Criacao de protocolo de crise com fluxo claro de acionamento e acompanhamento'
  ),
  'Capacitar gestores no protocolo CVV/saude mental; implantar Canal de Escuta como recurso permanente; garantir acesso imediato a psicologo em situacoes de crise',
  jsonb_build_array('Numero de colaboradores acolhidos','Ativacao do protocolo de crise','Adesao ao programa de apoio')
FROM drps.topicos WHERE codigo='T08' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;

-- 53 — T02 / interventiva
INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, nome, codigo, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT id, 'interventiva', 'alto_critico',
  'Prevencao do suicidio no ambiente de trabalho', '53',
  jsonb_build_array('Apoio Psicologico','Inteligencia Emocional para Lideres'),
  jsonb_build_array(
    'Treinamento de lideres e RH para identificar sinais de risco e acionar suporte imediato',
    'Criacao de protocolo de crise com fluxo claro de acionamento e acompanhamento'
  ),
  'Capacitar gestores no protocolo CVV/saude mental; implantar Canal de Escuta como recurso permanente; garantir acesso imediato a psicologo em situacoes de crise',
  jsonb_build_array('Numero de colaboradores acolhidos','Ativacao do protocolo de crise','Adesao ao programa de apoio')
FROM drps.topicos WHERE codigo='T02' AND versao_instrumento=1
ON CONFLICT (topico_id, tipo, nome) DO NOTHING;
