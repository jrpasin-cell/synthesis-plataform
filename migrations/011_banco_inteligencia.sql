-- =============================================================================
--  SYNTHESIS Platform — Migration 011: Banco de Inteligência
--
--  Cruzamento entre controles implantados e planos de ação no módulo DRPS.
--  Tabelas: controles_catalogo, empresa_controles, acoes_sugeridas,
--           controle_acao_relacao
--  Seed: 23 controles × 26 ações (13 tópicos × preventiva + interventiva)
--  Function: drps.fn_recomendacoes_inteligentes(aplicacao_id)
-- =============================================================================

BEGIN;

-- =============================================================================
--  1. TABELAS
-- =============================================================================

-- 1.1 Catálogo global de controles psicossociais
CREATE TABLE drps.controles_catalogo (
  id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  codigo      varchar(60) NOT NULL UNIQUE,
  nome        text        NOT NULL,
  categoria   text        NOT NULL
              CHECK (categoria IN (
                'governanca',
                'comunicacao',
                'carreira',
                'organizacao_trabalho',
                'saude_palestras'
              )),
  descricao   text
);

-- 1.2 Controles implantados por aplicação (normalizado, FK para catálogo)
CREATE TABLE drps.empresa_controles (
  id            uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  aplicacao_id  uuid        NOT NULL REFERENCES drps.aplicacoes(id) ON DELETE CASCADE,
  controle_id   uuid        NOT NULL REFERENCES drps.controles_catalogo(id) ON DELETE RESTRICT,
  implantado    boolean     NOT NULL DEFAULT true,
  observacao    text,
  registrado_em timestamptz NOT NULL DEFAULT NOW(),
  UNIQUE (aplicacao_id, controle_id)
);

CREATE INDEX empresa_controles_aplicacao_idx ON drps.empresa_controles(aplicacao_id);
CREATE INDEX empresa_controles_controle_idx  ON drps.empresa_controles(controle_id);

-- 1.3 Ações sugeridas por tópico (preventivas e interventivas)
CREATE TABLE drps.acoes_sugeridas (
  id                    uuid    PRIMARY KEY DEFAULT gen_random_uuid(),
  topico_id             uuid    NOT NULL REFERENCES drps.topicos(id) ON DELETE RESTRICT,
  tipo                  text    NOT NULL CHECK (tipo IN ('preventiva','interventiva')),
  nivel_risco           text    NOT NULL CHECK (nivel_risco IN ('baixo_medio','alto_critico')),
  programas             jsonb   NOT NULL DEFAULT '[]',
  acoes_organizacionais jsonb   NOT NULL DEFAULT '[]',
  sugestao_implantacao  text,
  indicadores           jsonb   NOT NULL DEFAULT '[]',
  UNIQUE (topico_id, tipo)
);

CREATE INDEX acoes_sugeridas_topico_idx ON drps.acoes_sugeridas(topico_id);

-- 1.4 Relação entre controles do catálogo e ações sugeridas (ISO 45003)
CREATE TABLE drps.controle_acao_relacao (
  id                  uuid  PRIMARY KEY DEFAULT gen_random_uuid(),
  controle_id         uuid  NOT NULL REFERENCES drps.controles_catalogo(id) ON DELETE CASCADE,
  acao_sugerida_id    uuid  NOT NULL REFERENCES drps.acoes_sugeridas(id)    ON DELETE CASCADE,
  tipo_relacao        text  NOT NULL
                      CHECK (tipo_relacao IN ('substitui','complementa','ausente')),
  descricao_relacao   text,
  UNIQUE (controle_id, acao_sugerida_id)
);

CREATE INDEX controle_acao_controle_idx ON drps.controle_acao_relacao(controle_id);
CREATE INDEX controle_acao_acao_idx     ON drps.controle_acao_relacao(acao_sugerida_id);

-- =============================================================================
--  2. RLS E GRANTS
-- =============================================================================

ALTER TABLE drps.controles_catalogo    ENABLE ROW LEVEL SECURITY;
ALTER TABLE drps.empresa_controles     ENABLE ROW LEVEL SECURITY;
ALTER TABLE drps.acoes_sugeridas       ENABLE ROW LEVEL SECURITY;
ALTER TABLE drps.controle_acao_relacao ENABLE ROW LEVEL SECURITY;

-- Catálogo e ações: leitura pública (anon + authenticated)
CREATE POLICY controles_catalogo_read ON drps.controles_catalogo
  FOR SELECT TO anon, authenticated USING (true);

CREATE POLICY acoes_sugeridas_read ON drps.acoes_sugeridas
  FOR SELECT TO anon, authenticated USING (true);

CREATE POLICY controle_acao_relacao_read ON drps.controle_acao_relacao
  FOR SELECT TO anon, authenticated USING (true);

-- Admin pode modificar catálogo e ações
CREATE POLICY controles_catalogo_admin ON drps.controles_catalogo
  FOR ALL TO authenticated
  USING (core.is_admin()) WITH CHECK (core.is_admin());

CREATE POLICY acoes_sugeridas_admin ON drps.acoes_sugeridas
  FOR ALL TO authenticated
  USING (core.is_admin()) WITH CHECK (core.is_admin());

CREATE POLICY controle_acao_relacao_admin ON drps.controle_acao_relacao
  FOR ALL TO authenticated
  USING (core.is_admin()) WITH CHECK (core.is_admin());

-- empresa_controles: autenticado gerencia (RLS filtra por aplicação via admin)
CREATE POLICY empresa_controles_admin ON drps.empresa_controles
  FOR ALL TO authenticated
  USING (core.is_admin()) WITH CHECK (core.is_admin());

GRANT SELECT                           ON drps.controles_catalogo    TO anon, authenticated;
GRANT SELECT                           ON drps.acoes_sugeridas        TO anon, authenticated;
GRANT SELECT                           ON drps.controle_acao_relacao  TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE   ON drps.empresa_controles      TO authenticated;

-- =============================================================================
--  3. SEED — drps.controles_catalogo (23 controles)
-- =============================================================================

INSERT INTO drps.controles_catalogo (codigo, nome, categoria, descricao) VALUES

  -- Governança e Políticas
  ('gov_canal_escuta',
   'Canal de Escuta / Ouvidoria',
   'governanca',
   'Canal sigiloso para relato de ocorrências, assédio e riscos psicossociais.'),

  ('gov_politica_antiassedio',
   'Política Antiassédio Formalizada',
   'governanca',
   'Documento formal que define proibições, procedimentos e penalidades para assédio moral e sexual.'),

  ('gov_codigo_etica',
   'Código de Ética / Conduta',
   'governanca',
   'Norma interna que estabelece valores, comportamentos esperados e limites na relação de trabalho.'),

  ('gov_comite_diversidade',
   'Comitê de Diversidade e Inclusão',
   'governanca',
   'Grupo formalmente constituído para promover equidade, diversidade e inclusão na organização.'),

  ('gov_cipa_psicossocial',
   'CIPA com Pauta Psicossocial Ativa',
   'governanca',
   'CIPA que inclui riscos psicossociais em sua pauta regular de reuniões e inspeções.'),

  -- Comunicação e Relacionamento
  ('com_pesquisa_clima',
   'Pesquisa de Clima Organizacional Periódica',
   'comunicacao',
   'Instrumento aplicado ao menos uma vez ao ano para medir percepção e bem-estar dos colaboradores.'),

  ('com_politicas_comunicacao',
   'Políticas de Comunicação Transparentes',
   'comunicacao',
   'Diretrizes formais que orientam como informações são transmitidas entre liderança e equipes.'),

  ('com_endomarketing',
   'Programa de Endomarketing',
   'comunicacao',
   'Conjunto de ações internas para engajamento, pertencimento e alinhamento cultural dos colaboradores.'),

  -- Carreira
  ('car_plano_cargos',
   'Plano de Cargos e Salários',
   'carreira',
   'Estrutura formal com faixas salariais, critérios de progressão e responsabilidades por cargo.'),

  ('car_pdi',
   'Plano de Desenvolvimento Individual (PDI)',
   'carreira',
   'Plano estruturado de desenvolvimento por colaborador, com metas, ações e acompanhamento periódico.'),

  ('car_capacitacao',
   'Programa de Capacitação Técnica Contínua',
   'carreira',
   'Trilha de treinamentos técnicos e comportamentais com carga horária mínima anual por função.'),

  ('car_reconhecimento',
   'Programa Estruturado de Reconhecimento',
   'carreira',
   'Iniciativa formal para reconhecer desempenho, comportamentos e conquistas dos colaboradores.'),

  -- Organização do Trabalho
  ('org_descricao_cargos',
   'Descrição Formal de Cargos e Responsabilidades',
   'organizacao_trabalho',
   'Documento por função com atividades, responsabilidades, competências e interfaces esperadas.'),

  ('org_flexibilidade',
   'Flexibilidade de Jornada / Home Office Formal',
   'organizacao_trabalho',
   'Política formalizada de flexibilidade de horário ou trabalho remoto com regras claras.'),

  ('org_rodizio',
   'Rodízio Formal de Tarefas e Funções',
   'organizacao_trabalho',
   'Programa de rotação planejada de atividades para reduzir monotonia e ampliar competências.'),

  ('org_gestao_participativa',
   'Gestão Participativa / Comitê de Melhoria',
   'organizacao_trabalho',
   'Estrutura que envolve colaboradores nas decisões operacionais e na melhoria de processos.'),

  ('org_simplificacao_processos',
   'Programa de Simplificação e Mapeamento de Processos',
   'organizacao_trabalho',
   'Iniciativa para mapear, eliminar gargalos e reduzir burocracia nos fluxos de trabalho.'),

  -- Programas de Saúde / Palestras
  ('sau_seguranca_psicologica',
   'Palestra: Segurança Psicológica',
   'saude_palestras',
   'Sensibilização sobre ambiente psicologicamente seguro para falar, errar e contribuir.'),

  ('sau_combate_assedio',
   'Palestra: Combate ao Assédio / Bullying',
   'saude_palestras',
   'Ação educativa sobre identificação, prevenção e denúncia de assédio moral e sexual.'),

  ('sau_janeiro_branco',
   'Palestra: Importância da Saúde Mental (Janeiro Branco)',
   'saude_palestras',
   'Campanha de conscientização sobre saúde mental, autoconhecimento e busca de ajuda.'),

  ('sau_setembro_amarelo',
   'Palestra: Combate ao Suicídio (Setembro Amarelo)',
   'saude_palestras',
   'Campanha de prevenção ao suicídio com foco em identificação de sinais e rede de apoio.'),

  ('sau_novembro_azul',
   'Palestra: Saúde Masculina (Novembro Azul)',
   'saude_palestras',
   'Campanha de conscientização sobre saúde física e mental masculina.'),

  ('sau_outubro_rosa',
   'Palestra: Saúde Feminina (Outubro Rosa)',
   'saude_palestras',
   'Campanha de conscientização sobre saúde física e mental feminina.');

-- =============================================================================
--  4. SEED — drps.acoes_sugeridas (26 linhas: 13 tópicos × 2 tipos)
-- =============================================================================

INSERT INTO drps.acoes_sugeridas
  (topico_id, tipo, nivel_risco, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
SELECT t.id, v.tipo, v.nivel_risco,
       v.programas::jsonb, v.acoes_organizacionais::jsonb,
       v.sugestao_implantacao, v.indicadores::jsonb
FROM drps.topicos t
JOIN (VALUES

  -- ── T01 — Assédio ────────────────────────────────────────────────────────
  ('T01','preventiva','baixo_medio',
   '["Programa de Prevenção ao Assédio Moral e Psicológico no Trabalho","Programa de Formação de Multiplicadores da Cultura do Cuidado","Programa de Treinamento para RH na implementação da NR-01"]',
   '["Elaborar e formalizar Política Antiassédio","Criar ou revisar Canal de Denúncia Sigiloso","Capacitar líderes sobre limites e conduta profissional","Divulgar a Política Antiassédio em todos os setores"]',
   'Iniciar pela formalização da Política Antiassédio e pela criação do Canal de Escuta. Em seguida, conduzir treinamentos de conscientização para toda a equipe.',
   '["N° de denúncias recebidas e investigadas","% de líderes capacitados em conduta profissional","N° de políticas formalizadas","Taxa de reincidência de ocorrências"]'),

  ('T01','interventiva','alto_critico',
   '["Programa de Apoio Psicológico","Programa de Inteligência Emocional para Líderes","Programa de Avaliação Psicológica Individual"]',
   '["Ativar protocolo de investigação imediata de casos reportados","Afastar preventivamente suspeitos de assédio durante investigação","Oferecer suporte psicológico emergencial às vítimas","Revisar toda a cadeia de liderança envolvida"]',
   'Prioridade máxima. Ativar protocolo de investigação imediatamente. Envolver RH, jurídico e Dra. Claudia para condução do caso.',
   '["Tempo médio de resolução de ocorrências","N° de afastamentos por assédio","N° de processos trabalhistas por assédio","Taxa de satisfação pós-intervenção"]'),

  -- ── T02 — Falta de suporte ───────────────────────────────────────────────
  ('T02','preventiva','baixo_medio',
   '["Programa de Saúde Mental e Clima Organizacional","Programa de Comunicação Assertiva e Não Agressiva","Programa de Treinamento para RH na implementação da NR-01"]',
   '["Estruturar supervisão e suporte ativo para todos os colaboradores","Criar programa de mentoria interna","Realizar reuniões 1:1 regulares entre líderes e equipes","Mapear setores com menor percepção de apoio"]',
   'Mapear os setores com menor percepção de suporte. Implementar estrutura de acompanhamento regular líderes-equipe.',
   '["Índice de satisfação com suporte da liderança","N° de colaboradores sem check-in regular com líder","N° de setores sem estrutura de supervisão ativa"]'),

  ('T02','interventiva','alto_critico',
   '["Programa de Apoio Psicológico","Programa de Inteligência Emocional para Líderes"]',
   '["Conduzir entrevistas individuais nos setores críticos","Reforçar presença ativa da liderança nos setores mais afetados","Criar grupos de apoio entre pares supervisionados pela psicóloga","Revisar modelo de gestão nos setores com alta gravidade"]',
   'Intervenção imediata via entrevistas individuais nos setores críticos. Revisar modelo de liderança e reforçar estrutura de apoio formal.',
   '["N° de entrevistas realizadas","Taxa de melhora no DRPS após intervenção","N° de líderes realocados ou capacitados"]'),

  -- ── T03 — Má gestão de mudanças ─────────────────────────────────────────
  ('T03','preventiva','baixo_medio',
   '["Programa de Comunicação Assertiva e Não Agressiva","Programa de Saúde Mental e Clima Organizacional"]',
   '["Criar plano de comunicação formal para mudanças organizacionais","Estabelecer comitê de mudança com representantes das equipes","Realizar rodadas de alinhamento antes de comunicar mudanças","Documentar e divulgar os motivos das mudanças"]',
   'Estruturar um protocolo de comunicação de mudanças. Envolver líderes de setor na disseminação das informações antes de anúncios gerais.',
   '["N° de mudanças comunicadas com antecedência mínima de 15 dias","Índice de percepção de transparência nas mudanças","N° de colaboradores que relatam insegurança por falta de informação"]'),

  ('T03','interventiva','alto_critico',
   '["Programa de Gestão do Estresse e Prevenção ao Burnout","Programa de Inteligência Emocional para Líderes"]',
   '["Realizar assembleias emergenciais de alinhamento","Disponibilizar canal direto com RH para dúvidas sobre mudanças","Conduzir pesquisa de clima segmentada pós-mudança","Revisar processo de gestão de mudanças com apoio externo"]',
   'Realizar assembleias de esclarecimento imediatamente. Disponibilizar suporte psicológico para colaboradores mais afetados pela incerteza.',
   '["N° de dúvidas respondidas no prazo","Taxa de absenteísmo durante processos de mudança","Índice de engajamento pós-mudança"]'),

  -- ── T04 — Baixa clareza de papel ────────────────────────────────────────
  ('T04','preventiva','baixo_medio',
   '["Programa de Comunicação Assertiva e Não Agressiva","Programa de Treinamento para RH na implementação da NR-01"]',
   '["Elaborar ou atualizar descrição formal de todos os cargos","Criar matriz RACI por setor","Implementar reuniões de alinhamento quinzenais por equipe","Formalizar metas e KPIs individuais"]',
   'Priorizar a elaboração das descrições de cargo. Implementar reuniões de alinhamento quinzenais para esclarecimento de responsabilidades.',
   '["% de cargos com descrição formalizada","% de colaboradores que conhecem suas metas individuais","N° de conflitos por sobreposição de funções"]'),

  ('T04','interventiva','alto_critico',
   '["Programa de Inteligência Emocional para Líderes","Programa de Avaliação Psicológica"]',
   '["Conduzir workshop emergencial de clareza de papéis por setor","Mapear e eliminar duplicidades e lacunas de função","Revisar estrutura organizacional dos setores críticos","Acompanhar individualmente colaboradores com maior confusão de papel"]',
   'Workshop emergencial de clareza de papéis em cada setor crítico. Envolver líderes diretos e RH para formalização imediata.',
   '["N° de colaboradores que relatam clareza de papel após intervenção","Redução de retrabalho por função mal definida","N° de conflitos por atribuição incorreta de tarefas"]'),

  -- ── T05 — Baixas recompensas ─────────────────────────────────────────────
  ('T05','preventiva','baixo_medio',
   '["Programa de Psicologia Positiva","Programa de Saúde Mental e Clima Organizacional"]',
   '["Implementar programa estruturado de reconhecimento","Criar cerimônia mensal ou trimestral de reconhecimento público","Revisar política salarial e de benefícios com benchmarking de mercado","Implementar feedback estruturado e regular"]',
   'Implantar programa de reconhecimento de baixo custo (feedback público, celebração de resultados). Em paralelo, revisar política salarial.',
   '["% de colaboradores que recebem feedback formal ao menos 1x por trimestre","Índice de satisfação com reconhecimento no DRPS","Taxa de turnover voluntário"]'),

  ('T05','interventiva','alto_critico',
   '["Programa de Apoio Psicológico","Programa de Avaliação Psicológica"]',
   '["Conduzir entrevistas de permanência nos setores críticos","Revisar urgentemente critérios de promoção e aumentos","Mapear colaboradores com risco de saída","Implementar benefício variável como sinal imediato de reconhecimento"]',
   'Entrevistas de permanência emergenciais. Sinalizar mudança imediata nos critérios de reconhecimento para evitar perda de talentos.',
   '["N° de colaboradores com entrevista de permanência realizada","Taxa de retenção nos setores críticos","N° de colaboradores identificados como risco de saída"]'),

  -- ── T06 — Baixo controle / autonomia ────────────────────────────────────
  ('T06','preventiva','baixo_medio',
   '["Programa de Inteligência Emocional para Líderes","Programa de Psicologia Positiva"]',
   '["Mapear processos com excesso de controle ou burocracia","Implementar delegação formal por nível de cargo","Criar grupos de melhoria com participação dos colaboradores","Revisar aprovações e hierarquias desnecessárias"]',
   'Mapear processos com excesso de controle. Implementar delegação formal e autonomia progressiva por cargo.',
   '["N° de aprovações eliminadas no mapeamento de processos","Índice de percepção de autonomia no DRPS","N° de iniciativas de melhoria lideradas por colaboradores"]'),

  ('T06','interventiva','alto_critico',
   '["Programa de Comunicação Assertiva e Não Agressiva","Programa de Formação de Multiplicadores da Cultura do Cuidado"]',
   '["Revisar urgentemente modelo de gestão microcontrolador nos setores críticos","Capacitar ou realocar líderes com perfil de controle excessivo","Implementar gestão por resultados em substituição à gestão por processo","Conduzir workshop de liderança participativa"]',
   'Intervenção direta com líderes dos setores críticos. Treinar e acompanhar transição para gestão por resultados.',
   '["N° de líderes capacitados em delegação","Redução de queixas sobre excesso de controle no DRPS","N° de decisões delegadas formalmente nos setores críticos"]'),

  -- ── T07 — Baixa justiça organizacional ──────────────────────────────────
  ('T07','preventiva','baixo_medio',
   '["Programa de Psicologia Positiva","Programa de Comunicação Assertiva e Não Agressiva"]',
   '["Formalizar critérios transparentes de avaliação de desempenho","Publicar política de promoções e movimentação interna","Criar mecanismo de recurso ou contestação de decisões de RH","Implementar auditoria semestral de equidade salarial"]',
   'Formalizar e publicar critérios de desempenho e promoção. Criar canal de recurso para decisões de RH.',
   '["% de colaboradores que conhecem os critérios de avaliação","N° de contestações de decisões de RH","Índice de percepção de justiça no DRPS"]'),

  ('T07','interventiva','alto_critico',
   '["Programa de Saúde Mental e Clima Organizacional","Programa de Formação de Multiplicadores da Cultura do Cuidado"]',
   '["Conduzir auditoria emergencial de equidade em promoções e salários","Rever casos de desligamento recentes com suspeita de injustiça","Implementar comunicação transparente sobre decisões já tomadas","Envolver representantes de colaboradores na revisão das políticas de RH"]',
   'Auditoria emergencial de equidade. Comunicar ativamente as ações corretivas para restaurar percepção de justiça.',
   '["N° de discrepâncias salariais corrigidas","Taxa de redução de queixas de injustiça após intervenção","N° de processos trabalhistas por discriminação"]'),

  -- ── T08 — Eventos violentos / traumáticos ───────────────────────────────
  ('T08','preventiva','baixo_medio',
   '["Programa de Saúde Mental e Clima Organizacional","Programa de Apoio Psicológico"]',
   '["Criar protocolo de resposta a incidentes críticos","Treinar líderes em primeiros socorros psicológicos","Mapear funções de maior exposição a eventos adversos","Criar rede de suporte interno para colaboradores expostos"]',
   'Estruturar protocolo de resposta a incidentes críticos. Treinar líderes em primeiros socorros psicológicos antes que situações ocorram.',
   '["N° de líderes treinados em primeiros socorros psicológicos","% de funções com protocolo de resposta mapeado","Tempo médio de resposta a incidentes reportados"]'),

  ('T08','interventiva','alto_critico',
   '["Programa de Gestão do Estresse e Prevenção ao Burnout","Programa de Prevenção e Manejo da Ansiedade","Programa de Avaliação Psicológica"]',
   '["Ativar suporte psicológico emergencial para envolvidos","Realizar debriefing estruturado com equipe após incidente grave","Afastar temporariamente colaboradores com trauma agudo","Notificar eSocial e acionar SESMT conforme NR-1"]',
   'Intervenção psicológica emergencial. Debriefing obrigatório e avaliação individual de todos os expostos ao evento. Acionamento imediato do protocolo NR-1.',
   '["N° de colaboradores com suporte psicológico pós-trauma","N° de afastamentos por trauma ocupacional","Tempo de retorno ao trabalho pós-incidente"]'),

  -- ── T09 — Subcarga ───────────────────────────────────────────────────────
  ('T09','preventiva','baixo_medio',
   '["Programa de Psicologia Positiva","Programa de Inteligência Emocional para Líderes"]',
   '["Mapear funções com baixa demanda e redesenhar atividades","Implementar planos de desenvolvimento para colaboradores subocupados","Criar programa de job rotation para diversificação de tarefas","Envolver colaboradores em projetos transversais"]',
   'Mapear setores com subcarga e redesenhar atividades. Implementar job rotation e projetos transversais para engajar colaboradores.',
   '["N° de funções redesenhadas por subcarga","Índice de engajamento nos setores com histórico de subcarga","N° de colaboradores em job rotation"]'),

  ('T09','interventiva','alto_critico',
   '["Programa de Avaliação Psicológica","Programa de Saúde Mental e Clima Organizacional"]',
   '["Conduzir avaliação individual nos setores com alta subcarga","Revisar dimensionamento de equipe — possível superdimensionamento","Criar plano de realocação ou enriquecimento do trabalho","Implementar plano de desenvolvimento acelerado"]',
   'Avaliação individual urgente. Revisar dimensionamento e implementar plano de realocação ou enriquecimento do trabalho.',
   '["N° de colaboradores realocados ou com função enriquecida","Taxa de absenteísmo por desengajamento","N° de avaliações psicológicas realizadas"]'),

  -- ── T10 — Sobrecarga ─────────────────────────────────────────────────────
  ('T10','preventiva','baixo_medio',
   '["Programa de Gestão do Estresse e Prevenção ao Burnout","Programa de Equilíbrio Vida-Trabalho"]',
   '["Mapear carga de trabalho por setor e função","Revisar dimensionamento de equipe para setores sobrecarregados","Implementar política de desconexão digital fora do expediente","Criar protocolo de priorização de tarefas"]',
   'Mapear carga de trabalho por função. Revisar dimensionamento e implementar política de desconexão digital como medida imediata.',
   '["Média de horas extras por setor","Índice de presenteísmo","N° de afastamentos por Burnout ou CID F43"]'),

  ('T10','interventiva','alto_critico',
   '["Programa de Apoio Psicológico","Programa de Prevenção e Manejo da Ansiedade","Programa de Avaliação Psicológica"]',
   '["Conduzir avaliação médica e psicológica nos setores críticos","Redistribuir carga de trabalho emergencialmente","Ativar afastamentos preventivos quando indicado","Acionar médico do trabalho e SESMT para avaliação coletiva"]',
   'Intervenção emergencial: avaliação médica e psicológica coletiva. Redistribuição imediata de carga e afastamentos preventivos quando indicados.',
   '["N° de afastamentos por sobrecarga","Redução de horas extras após intervenção","N° de colaboradores com risco de Burnout avaliados"]'),

  -- ── T11 — Maus relacionamentos ───────────────────────────────────────────
  ('T11','preventiva','baixo_medio',
   '["Programa de Comunicação Assertiva e Não Agressiva","Programa de Inteligência Emocional para Líderes"]',
   '["Implementar protocolo de mediação de conflitos internos","Treinar líderes em gestão de conflitos","Criar programa de integração entre setores","Mapear histórico de conflitos por setor"]',
   'Implementar protocolo de mediação de conflitos. Treinar líderes em gestão de conflitos e criar atividades de integração entre equipes.',
   '["N° de conflitos mediados formalmente","Índice de percepção de relacionamento no DRPS","N° de líderes capacitados em gestão de conflitos"]'),

  ('T11','interventiva','alto_critico',
   '["Programa de Prevenção ao Assédio Moral e Psicológico no Trabalho","Programa de Formação de Multiplicadores da Cultura do Cuidado"]',
   '["Conduzir mediação formal entre partes em conflito","Avaliar necessidade de realocação de colaboradores","Ativar Canal de Escuta para denúncias veladas","Revisar dinâmica de liderança nos setores com alta conflitualidade"]',
   'Mediação formal imediata nos setores críticos. Envolver psicóloga para condução do processo e avaliar realocações quando necessário.',
   '["N° de mediações formais realizadas","N° de realocações por conflito interpessoal","Taxa de reincidência de conflitos após mediação"]'),

  -- ── T12 — Difícil comunicação ────────────────────────────────────────────
  ('T12','preventiva','baixo_medio',
   '["Programa de Comunicação Assertiva e Não Agressiva","Programa de Saúde Mental e Clima Organizacional"]',
   '["Mapear funções com dificuldade de comunicação (turno, externo, distância)","Implementar ferramentas digitais de comunicação adaptadas à realidade","Criar protocolos de comunicação por função e contexto","Garantir briefing e debriefing em turnos"]',
   'Mapear funções com dificuldade de comunicação. Implementar ferramentas e protocolos adaptados a cada contexto de trabalho.',
   '["N° de funções com protocolo de comunicação formal","N° de ocorrências por falha de comunicação","Índice de satisfação com comunicação interna"]'),

  ('T12','interventiva','alto_critico',
   '["Programa de Inteligência Emocional para Líderes","Programa de Formação de Multiplicadores da Cultura do Cuidado"]',
   '["Realizar diagnóstico técnico das barreiras de comunicação por setor","Implementar solução de comunicação emergencial (grupos, rádio, app)","Designar multiplicador de comunicação por turno/setor","Revisar estrutura de turnos para reduzir isolamento comunicativo"]',
   'Diagnóstico técnico das barreiras por setor. Implementar solução emergencial e designar responsável por turno.',
   '["Tempo médio de transmissão de informações críticas","N° de erros por falha de comunicação","N° de colaboradores sem acesso a canal oficial de comunicação"]'),

  -- ── T13 — Trabalho remoto / isolado ─────────────────────────────────────
  ('T13','preventiva','baixo_medio',
   '["Programa de Saúde Mental e Clima Organizacional","Programa de Equilíbrio Vida-Trabalho"]',
   '["Criar política formal de trabalho remoto com diretrizes de comunicação","Estabelecer check-ins regulares com colaboradores remotos","Promover encontros presenciais periódicos (mensais ou trimestrais)","Mapear colaboradores em isolamento funcional"]',
   'Criar política formal de trabalho remoto. Implementar check-ins regulares e encontros presenciais periódicos para reduzir isolamento.',
   '["N° de colaboradores remotos com check-in regular","Frequência de encontros presenciais por equipe remota","Índice de percepção de pertencimento organizacional"]'),

  ('T13','interventiva','alto_critico',
   '["Programa de Apoio Psicológico","Programa de Prevenção e Manejo da Ansiedade"]',
   '["Conduzir entrevistas individuais com colaboradores em isolamento","Avaliar necessidade de retorno presencial temporário","Criar programa de pares virtuais para suporte entre remotos","Revisar modelo de trabalho remoto nos setores críticos"]',
   'Entrevistas individuais emergenciais com colaboradores em isolamento. Avaliar retorno presencial temporário e criar pares de suporte virtual.',
   '["N° de colaboradores remotos com avaliação psicológica realizada","Taxa de absenteísmo em colaboradores remotos","N° de colaboradores retornados ao presencial por isolamento crítico"]')

) AS v(topico_codigo, tipo, nivel_risco, programas, acoes_organizacionais, sugestao_implantacao, indicadores)
ON t.codigo = v.topico_codigo AND t.versao_instrumento = 1;

-- =============================================================================
--  5. SEED — drps.controle_acao_relacao
--
--  Mapeamento baseado em CONTROLE_TOPICOS (painel.html) + ISO 45003.
--  tipo_relacao:
--    substitui  → controle implantado cobre diretamente o risco da ação preventiva
--    complementa → controle potencializa a ação (ambos recomendados juntos)
--    ausente    → ausência deste controle torna a ação crítica e urgente
-- =============================================================================

WITH mappings(controle_codigo, topico_codigo, tipo_prev, desc_prev, tipo_int, desc_int) AS (VALUES

  -- gov_canal_escuta → T01, T07, T08, T11
  ('gov_canal_escuta','T01','ausente',
   'Sem Canal de Escuta, casos de assédio não chegam ao RH — a ausência deste controle é a principal causa que torna o programa preventivo crítico.',
   'complementa',
   'Canal de Escuta ativo complementa a intervenção ao garantir canal seguro para denúncias durante a crise.'),
  ('gov_canal_escuta','T07','substitui',
   'Canal de Escuta oferece mecanismo de recurso e contestação, cobrindo diretamente a demanda por justiça organizacional.',
   'complementa',
   'Canal de Escuta complementa a intervenção ao dar voz aos colaboradores que percebem injustiça.'),
  ('gov_canal_escuta','T08','substitui',
   'Canal de Escuta permite relato imediato de eventos traumáticos, substituindo a necessidade de criação de canal específico para este risco.',
   'complementa',
   'Canal de Escuta ativo agiliza o acionamento do protocolo de suporte pós-trauma.'),
  ('gov_canal_escuta','T11','substitui',
   'Canal de Escuta cobre diretamente a necessidade de protocolo de denúncia de conflitos e maus relacionamentos.',
   'complementa',
   'Canal de Escuta complementa a mediação formal ao capturar conflitos velados.'),

  -- gov_politica_antiassedio → T01, T08
  ('gov_politica_antiassedio','T01','ausente',
   'Sem Política Antiassédio formalizada, o programa preventivo não tem amparo normativo — a ausência desta política torna a ação urgente.',
   'complementa',
   'Política Antiassédio formalizada é o instrumento jurídico que ampara toda intervenção em casos graves.'),
  ('gov_politica_antiassedio','T08','substitui',
   'Política Antiassédio inclui protocolos de resposta a violência que substituem a necessidade de criação de protocolo específico para eventos traumáticos.',
   'complementa',
   'Política Antiassédio define o rito formal de investigação durante a intervenção em eventos graves.'),

  -- gov_codigo_etica → T01, T07, T11
  ('gov_codigo_etica','T01','substitui',
   'Código de Ética estabelece limites de conduta que reduzem a urgência de programas preventivos isolados.',
   'complementa',
   'Código de Ética é referência normativa para toda intervenção em casos de assédio.'),
  ('gov_codigo_etica','T07','substitui',
   'Código de Ética com critérios claros de conduta e decisão reduz a percepção de injustiça organizacional.',
   'complementa',
   'Código de Ética fundamenta as decisões corretivas durante intervenção por injustiça percebida.'),
  ('gov_codigo_etica','T11','substitui',
   'Código de Ética define padrões de relacionamento interpessoal, reduzindo a incidência de maus relacionamentos.',
   'complementa',
   'Código de Ética é referência para mediação formal de conflitos graves.'),

  -- gov_comite_diversidade → T01, T07, T11
  ('gov_comite_diversidade','T01','substitui',
   'Comitê de Diversidade monitora casos de assédio e preconceito, substituindo parte da função do programa preventivo.',
   'complementa',
   'Comitê de Diversidade apoia a investigação e dá legitimidade à intervenção em casos de assédio.'),
  ('gov_comite_diversidade','T07','substitui',
   'Comitê de Diversidade promove equidade e reduz percepção de injustiça organizacional.',
   'complementa',
   'Comitê de Diversidade reforça ações corretivas de equidade durante intervenção.'),
  ('gov_comite_diversidade','T11','substitui',
   'Comitê de Diversidade atua na mediação de conflitos relacionados à diversidade e inclusão.',
   'complementa',
   'Comitê de Diversidade apoia a resolução de conflitos interpessoais com viés de discriminação.'),

  -- gov_cipa_psicossocial → T01, T02, T08, T10
  ('gov_cipa_psicossocial','T01','substitui',
   'CIPA com pauta psicossocial monitora e previne assédio ativamente, cobrindo parte do escopo preventivo.',
   'complementa',
   'CIPA apoia o protocolo de investigação e fornece dados para intervenção em casos de assédio.'),
  ('gov_cipa_psicossocial','T02','complementa',
   'CIPA com pauta psicossocial identifica lacunas de suporte e propõe melhorias, complementando ações de apoio.',
   'complementa',
   'CIPA fornece diagnóstico coletivo que orienta a intervenção em setores com baixo suporte.'),
  ('gov_cipa_psicossocial','T08','substitui',
   'CIPA com pauta psicossocial inclui protocolo de resposta a incidentes críticos no seu escopo de atuação.',
   'complementa',
   'CIPA aciona rede de suporte e documenta eventos traumáticos durante a intervenção.'),
  ('gov_cipa_psicossocial','T10','complementa',
   'CIPA monitora cargas de trabalho e sinaliza riscos de sobrecarga antes que se tornem críticos.',
   'complementa',
   'CIPA apoia redistribuição de carga e acompanha retorno ao trabalho pós-intervenção.'),

  -- com_pesquisa_clima → T02, T03, T05, T07, T11
  ('com_pesquisa_clima','T02','complementa',
   'Pesquisa de Clima mede percepção de suporte e identifica setores com maior carência, orientando as ações preventivas.',
   'complementa',
   'Pesquisa de Clima pós-intervenção mede a eficácia das ações de suporte adotadas.'),
  ('com_pesquisa_clima','T03','complementa',
   'Pesquisa de Clima mensura impacto de mudanças organizacionais na percepção dos colaboradores.',
   'complementa',
   'Pesquisa de Clima aplicada pós-mudança identifica setores que precisam de intervenção adicional.'),
  ('com_pesquisa_clima','T05','complementa',
   'Pesquisa de Clima mede satisfação com reconhecimento e orienta ajustes na política de recompensas.',
   'complementa',
   'Pesquisa de Clima pós-intervenção valida se as ações de reconhecimento surtiram efeito.'),
  ('com_pesquisa_clima','T07','complementa',
   'Pesquisa de Clima monitora percepção de justiça e equidade, orientando ações preventivas.',
   'complementa',
   'Pesquisa de Clima pós-intervenção mede recuperação da percepção de justiça organizacional.'),
  ('com_pesquisa_clima','T11','complementa',
   'Pesquisa de Clima mapeia qualidade dos relacionamentos e sinaliza setores com alto conflito.',
   'complementa',
   'Pesquisa de Clima após mediação avalia se os relacionamentos melhoraram.'),

  -- com_politicas_comunicacao → T03, T04, T12, T13
  ('com_politicas_comunicacao','T03','substitui',
   'Políticas de Comunicação Transparentes estruturam a disseminação de mudanças, reduzindo a urgência de programas específicos.',
   'complementa',
   'Políticas de Comunicação orientam os assembleias emergenciais e canais de esclarecimento.'),
  ('com_politicas_comunicacao','T04','complementa',
   'Políticas de Comunicação Transparentes reduzem ambiguidade de função ao definir fluxos claros de informação.',
   'complementa',
   'Políticas de Comunicação orientam os workshops emergenciais de clareza de papéis.'),
  ('com_politicas_comunicacao','T12','substitui',
   'Políticas de Comunicação Transparentes definem protocolos formais que reduzem barreiras de comunicação.',
   'complementa',
   'Políticas de Comunicação orientam a implementação de soluções emergenciais de comunicação.'),
  ('com_politicas_comunicacao','T13','substitui',
   'Políticas de Comunicação com diretrizes para trabalho remoto reduzem o isolamento comunicativo.',
   'complementa',
   'Políticas de Comunicação estruturam os check-ins e canais para colaboradores em isolamento.'),

  -- com_endomarketing → T03, T05, T11
  ('com_endomarketing','T03','complementa',
   'Programa de Endomarketing reforça pertencimento durante mudanças, complementando a comunicação formal.',
   'complementa',
   'Endomarketing transmite mensagens de estabilidade e cuidado durante crises de mudança.'),
  ('com_endomarketing','T05','complementa',
   'Programa de Endomarketing inclui iniciativas de reconhecimento público que complementam o programa de recompensas.',
   'complementa',
   'Endomarketing reforça mensagem de valorização durante intervenção por baixo reconhecimento.'),
  ('com_endomarketing','T11','complementa',
   'Programa de Endomarketing promove cultura de colaboração e pertencimento, reduzindo conflitos.',
   'complementa',
   'Endomarketing reforça valores de respeito durante intervenção em relacionamentos conflituosos.'),

  -- car_plano_cargos → T04, T05, T07
  ('car_plano_cargos','T04','substitui',
   'Plano de Cargos formaliza responsabilidades e expectativas por função, substituindo diretamente a ação de clareza de papel.',
   'complementa',
   'Plano de Cargos é referência para o workshop emergencial de clareza de papéis.'),
  ('car_plano_cargos','T05','substitui',
   'Plano de Cargos com faixas salariais transparentes endereça diretamente a percepção de baixa recompensa.',
   'complementa',
   'Plano de Cargos orienta a revisão emergencial de critérios de promoção e aumentos.'),
  ('car_plano_cargos','T07','substitui',
   'Plano de Cargos com critérios claros de progressão reduz percepção de injustiça organizacional.',
   'complementa',
   'Plano de Cargos é o instrumento de transparência que fundamenta a auditoria de equidade.'),

  -- car_pdi → T04, T05, T06, T09
  ('car_pdi','T04','complementa',
   'PDI alinha expectativas de carreira e reduz confusão de papel ao definir metas individuais claras.',
   'complementa',
   'PDI orienta o plano individual de desenvolvimento durante a intervenção em clareza de papel.'),
  ('car_pdi','T05','complementa',
   'PDI cria percepção de investimento no colaborador, complementando o programa de reconhecimento.',
   'complementa',
   'PDI demonstra compromisso da empresa com o colaborador durante intervenção por baixo reconhecimento.'),
  ('car_pdi','T06','complementa',
   'PDI aumenta percepção de autonomia ao dar ao colaborador controle sobre seu próprio desenvolvimento.',
   'complementa',
   'PDI é ferramenta de empoderamento durante intervenção em baixa autonomia.'),
  ('car_pdi','T09','substitui',
   'PDI redireciona colaboradores subocupados para desenvolvimento, substituindo a necessidade de job rotation imediato.',
   'complementa',
   'PDI estrutura o plano de desenvolvimento acelerado durante intervenção em subcarga.'),

  -- car_capacitacao → T04, T05, T06, T09
  ('car_capacitacao','T04','complementa',
   'Programa de Capacitação reduz confusão de papel ao qualificar colaboradores para suas funções.',
   'complementa',
   'Capacitação é ferramenta de suporte durante a intervenção em clareza de papel.'),
  ('car_capacitacao','T05','complementa',
   'Programa de Capacitação sinaliza investimento da empresa, complementando a percepção de reconhecimento.',
   'complementa',
   'Capacitação reforça a mensagem de valorização durante intervenção por baixo reconhecimento.'),
  ('car_capacitacao','T06','complementa',
   'Programa de Capacitação aumenta competência e confiança, facilitando o exercício de autonomia.',
   'complementa',
   'Capacitação viabiliza a transição para gestão por resultados durante intervenção em autonomia.'),
  ('car_capacitacao','T09','substitui',
   'Programa de Capacitação Técnica Contínua elimina subcarga ao ampliar o escopo de atuação dos colaboradores.',
   'complementa',
   'Capacitação é o principal instrumento de enriquecimento do trabalho durante intervenção em subcarga.'),

  -- car_reconhecimento → T05, T07
  ('car_reconhecimento','T05','substitui',
   'Programa Estruturado de Reconhecimento substitui diretamente as ações de implementação de reconhecimento.',
   'complementa',
   'Programa de Reconhecimento ativo acelera os resultados da intervenção por baixo reconhecimento.'),
  ('car_reconhecimento','T07','complementa',
   'Programa de Reconhecimento transparente e baseado em critérios claros reduz percepção de injustiça.',
   'complementa',
   'Programa de Reconhecimento reforça equidade durante intervenção em justiça organizacional.'),

  -- org_descricao_cargos → T04, T06
  ('org_descricao_cargos','T04','ausente',
   'Sem Descrição Formal de Cargos, a confusão de papel é estrutural — a ausência deste controle é a causa raiz e torna a ação crítica.',
   'complementa',
   'Descrição de Cargos é o produto mínimo viável do workshop emergencial de clareza de papéis.'),
  ('org_descricao_cargos','T06','substitui',
   'Descrição Formal de Cargos com escopo de decisão definido substitui a necessidade de mapeamento de autonomia.',
   'complementa',
   'Descrição de Cargos orienta a implementação de delegação formal durante intervenção.'),

  -- org_flexibilidade → T10, T13
  ('org_flexibilidade','T10','substitui',
   'Política de Flexibilidade de Jornada reduz sobrecarga ao permitir ajuste de horários e trabalho remoto.',
   'complementa',
   'Flexibilidade é ferramenta imediata de redistribuição de carga durante intervenção em sobrecarga.'),
  ('org_flexibilidade','T13','substitui',
   'Política de Home Office Formal reduz isolamento ao estruturar o trabalho remoto com diretrizes claras.',
   'complementa',
   'Política de Flexibilidade orienta o modelo de trabalho remoto durante intervenção em isolamento.'),

  -- org_rodizio → T06, T09
  ('org_rodizio','T06','substitui',
   'Rodízio Formal de Tarefas aumenta autonomia ao dar variedade e controle sobre diferentes atividades.',
   'complementa',
   'Rodízio é ferramenta de empoderamento durante intervenção em baixa autonomia.'),
  ('org_rodizio','T09','substitui',
   'Rodízio Formal elimina subcarga ao distribuir tarefas variadas entre colaboradores.',
   'complementa',
   'Rodízio é a principal medida estrutural de diversificação durante intervenção em subcarga.'),

  -- org_gestao_participativa → T03, T06, T07
  ('org_gestao_participativa','T03','complementa',
   'Gestão Participativa envolve colaboradores nas decisões de mudança, reduzindo resistência e insegurança.',
   'complementa',
   'Comitê de Melhoria é o canal para assembleias emergenciais durante crises de mudança.'),
  ('org_gestao_participativa','T06','substitui',
   'Gestão Participativa aumenta percepção de autonomia ao incluir colaboradores nas decisões operacionais.',
   'complementa',
   'Comitê de Melhoria é o instrumento de transição para gestão por resultados durante intervenção.'),
  ('org_gestao_participativa','T07','complementa',
   'Gestão Participativa aumenta percepção de justiça ao dar voz ativa aos colaboradores nas decisões.',
   'complementa',
   'Comitê de Melhoria dá legitimidade às ações corretivas durante intervenção por injustiça.'),

  -- org_simplificacao_processos → T04, T06, T10
  ('org_simplificacao_processos','T04','complementa',
   'Mapeamento de Processos clarifica responsabilidades ao eliminar sobreposições e lacunas funcionais.',
   'complementa',
   'Simplificação de Processos é base para redesenho de funções durante intervenção em clareza de papel.'),
  ('org_simplificacao_processos','T06','substitui',
   'Programa de Simplificação reduz burocracia excessiva, aumentando percepção de autonomia.',
   'complementa',
   'Simplificação de Processos reduz dependências hierárquicas durante intervenção em autonomia.'),
  ('org_simplificacao_processos','T10','substitui',
   'Programa de Simplificação reduz retrabalho e gargalos que causam sobrecarga operacional.',
   'complementa',
   'Simplificação de Processos é medida estrutural de alívio de carga durante intervenção em sobrecarga.'),

  -- sau_seguranca_psicologica → T01, T02, T07, T11
  ('sau_seguranca_psicologica','T01','complementa',
   'Palestra de Segurança Psicológica cria cultura de cuidado que complementa os programas preventivos de assédio.',
   'complementa',
   'Palestra reforça o ambiente de abertura necessário para que vítimas denunciem durante a intervenção.'),
  ('sau_seguranca_psicologica','T02','complementa',
   'Palestra de Segurança Psicológica incentiva colaboradores a expressarem dificuldades, fortalecendo a rede de suporte.',
   'complementa',
   'Palestra prepara a equipe para receber e apoiar colegas durante intervenção por falta de suporte.'),
  ('sau_seguranca_psicologica','T07','complementa',
   'Palestra de Segurança Psicológica fortalece percepção de que a empresa se preocupa com o bem-estar, complementando ações de justiça.',
   'complementa',
   'Palestra reforça a mudança cultural durante intervenção por injustiça organizacional.'),
  ('sau_seguranca_psicologica','T11','complementa',
   'Palestra de Segurança Psicológica reduz barreiras para expressão honesta, diminuindo tensões interpessoais.',
   'complementa',
   'Palestra cria base cultural para a mediação formal de conflitos.'),

  -- sau_combate_assedio → T01, T08, T11
  ('sau_combate_assedio','T01','complementa',
   'Palestra de Combate ao Assédio conscientiza sobre identificação e denúncia, complementando a política preventiva.',
   'complementa',
   'Palestra reforça conhecimento sobre protocolos de denúncia durante intervenção em casos de assédio.'),
  ('sau_combate_assedio','T08','complementa',
   'Palestra de Combate ao Assédio inclui conteúdo sobre violência e eventos traumáticos no trabalho.',
   'complementa',
   'Palestra reforça cultura de cuidado e denúncia durante intervenção em eventos traumáticos.'),
  ('sau_combate_assedio','T11','complementa',
   'Palestra de Combate ao Assédio aborda bullying e conflitos interpessoais, complementando ações de relacionamento.',
   'complementa',
   'Palestra educa sobre limites de relacionamento durante intervenção em maus relacionamentos.'),

  -- sau_janeiro_branco → T02, T05, T10, T13
  ('sau_janeiro_branco','T02','complementa',
   'Palestra de Saúde Mental incentiva colaboradores a buscar suporte, complementando a estrutura de apoio.',
   'complementa',
   'Palestra reduz estigma na busca de suporte durante intervenção em falta de apoio.'),
  ('sau_janeiro_branco','T05','complementa',
   'Campanha de Saúde Mental promove autocuidado e satisfação pessoal, complementando programas de reconhecimento.',
   'complementa',
   'Palestra reforça valorização do colaborador durante intervenção por baixo reconhecimento.'),
  ('sau_janeiro_branco','T10','complementa',
   'Campanha de Saúde Mental conscientiza sobre sinais de Burnout e incentiva busca de ajuda, complementando controles de sobrecarga.',
   'complementa',
   'Palestra capacita colaboradores a identificar e comunicar sobrecarga durante intervenção.'),
  ('sau_janeiro_branco','T13','complementa',
   'Campanha de Saúde Mental aborda impacto do isolamento e promove autocuidado em trabalho remoto.',
   'complementa',
   'Palestra apoia colaboradores em isolamento durante intervenção em trabalho remoto.'),

  -- sau_setembro_amarelo → T08, T10, T13
  ('sau_setembro_amarelo','T08','complementa',
   'Campanha do Setembro Amarelo aborda crises existenciais graves, complementando protocolo de resposta a eventos traumáticos.',
   'complementa',
   'Campanha do Setembro Amarelo reforça rede de apoio durante intervenção em eventos traumáticos graves.'),
  ('sau_setembro_amarelo','T10','complementa',
   'Campanha do Setembro Amarelo aborda esgotamento como fator de risco, complementando controles de sobrecarga.',
   'complementa',
   'Campanha reforça importância do suporte psicológico durante intervenção em sobrecarga crítica.'),
  ('sau_setembro_amarelo','T13','complementa',
   'Campanha do Setembro Amarelo aborda isolamento como fator de risco para saúde mental.',
   'complementa',
   'Campanha reforça importância de conexão durante intervenção em trabalho remoto e isolado.'),

  -- sau_novembro_azul → T08, T10
  ('sau_novembro_azul','T08','complementa',
   'Campanha do Novembro Azul aborda saúde masculina e impacto emocional de eventos adversos.',
   'complementa',
   'Campanha reforça cuidado integral com colaboradores expostos a eventos traumáticos.'),
  ('sau_novembro_azul','T10','complementa',
   'Campanha do Novembro Azul aborda estresse e saúde masculina em contextos de alta demanda.',
   'complementa',
   'Campanha reforça autocuidado e busca de apoio durante intervenção em sobrecarga.'),

  -- sau_outubro_rosa → T08, T10
  ('sau_outubro_rosa','T08','complementa',
   'Campanha do Outubro Rosa aborda saúde feminina e impacto emocional de situações adversas.',
   'complementa',
   'Campanha reforça cuidado integral com colaboradoras expostas a eventos traumáticos.'),
  ('sau_outubro_rosa','T10','complementa',
   'Campanha do Outubro Rosa aborda estresse e saúde feminina em contextos de alta demanda.',
   'complementa',
   'Campanha reforça autocuidado e busca de apoio durante intervenção em sobrecarga.')

)
INSERT INTO drps.controle_acao_relacao
  (controle_id, acao_sugerida_id, tipo_relacao, descricao_relacao)
SELECT
  cc.id,
  acs.id,
  CASE acs.tipo WHEN 'preventiva' THEN m.tipo_prev ELSE m.tipo_int END,
  CASE acs.tipo WHEN 'preventiva' THEN m.desc_prev ELSE m.desc_int END
FROM mappings m
JOIN drps.controles_catalogo cc ON cc.codigo = m.controle_codigo
JOIN drps.topicos t             ON t.codigo  = m.topico_codigo AND t.versao_instrumento = 1
JOIN drps.acoes_sugeridas acs   ON acs.topico_id = t.id
ON CONFLICT (controle_id, acao_sugerida_id) DO NOTHING;

-- =============================================================================
--  6. MIGRAÇÃO — controles_implantados → empresa_controles
--  Copia dados existentes para a tabela normalizada (sem registrado_por).
-- =============================================================================

INSERT INTO drps.empresa_controles (aplicacao_id, controle_id, implantado, observacao)
SELECT
  ci.aplicacao_id,
  cc.id,
  true,
  ci.observacao
FROM drps.controles_implantados ci
JOIN drps.controles_catalogo cc ON cc.codigo = ci.controle_codigo
ON CONFLICT (aplicacao_id, controle_id) DO NOTHING;

-- =============================================================================
--  7. FUNÇÃO — drps.fn_recomendacoes_inteligentes(p_aplicacao_id uuid)
--
--  Cruza riscos identificados (DRPS + avaliação de probabilidade) com os
--  controles implantados pela empresa e retorna recomendação por fator:
--    'manter'   → risco baixo/médio com boa cobertura de controles
--    'melhorar' → risco médio/alto com controles parciais
--    'implantar'→ risco alto/crítico com poucos ou nenhum controle
-- =============================================================================

CREATE OR REPLACE FUNCTION drps.fn_recomendacoes_inteligentes(p_aplicacao_id uuid)
RETURNS TABLE (
  topico_id               uuid,
  topico_codigo           varchar(5),
  topico_nome             text,
  gravidade_media         numeric,
  grav_classe             smallint,
  prob_classe             smallint,
  nivel_risco             smallint,
  nivel_label             text,
  n_controles_total       bigint,
  n_controles_implantados bigint,
  cobertura_pct           numeric,
  recomendacao            text,
  texto_recomendacao      text
)
LANGUAGE sql STABLE
SECURITY DEFINER
AS $$
WITH

-- Passo 1: média de gravidade corrigida por tópico (escala 0-4, lógica D/I)
grav AS (
  SELECT
    q.topico_id,
    ROUND(
      AVG(
        CASE q.logica
          WHEN 'I' THEN 4.0 - (r.respostas->>(q.codigo))::numeric
          ELSE            (r.respostas->>(q.codigo))::numeric
        END
      )::numeric, 4
    ) AS grav_media
  FROM drps.respostas r
  JOIN drps.questoes q
    ON q.versao_instrumento = 1
   AND q.ativo = true
   AND (r.respostas->>(q.codigo)) IS NOT NULL
  WHERE r.aplicacao_id = p_aplicacao_id
  GROUP BY q.topico_id
),

-- Passo 2: classificação de gravidade (limiares DRPS)
grav_classificada AS (
  SELECT
    topico_id,
    grav_media,
    CASE
      WHEN grav_media <= 1.66 THEN 1
      WHEN grav_media <= 2.32 THEN 2
      ELSE 3
    END::smallint AS grav_classe
  FROM grav
),

-- Passo 3: probabilidade máxima por tópico (pior setor avaliado)
prob AS (
  SELECT
    topico_id,
    MAX(classificacao)::smallint AS prob_classe
  FROM drps.avaliacoes_probabilidade
  WHERE aplicacao_id = p_aplicacao_id
  GROUP BY topico_id
),

-- Passo 4: controles do catálogo relacionados a cada tópico
ctrl_catalogo AS (
  SELECT DISTINCT
    acs.topico_id,
    cc.codigo AS controle_codigo
  FROM drps.controle_acao_relacao car
  JOIN drps.controles_catalogo cc  ON cc.id  = car.controle_id
  JOIN drps.acoes_sugeridas    acs ON acs.id = car.acao_sugerida_id
),

-- Passo 5: contagem de controles implantados por tópico
ctrl_contagem AS (
  SELECT
    ct.topico_id,
    COUNT(DISTINCT ct.controle_codigo)  AS n_total,
    COUNT(DISTINCT ci.controle_codigo)  AS n_implantados
  FROM ctrl_catalogo ct
  LEFT JOIN drps.controles_implantados ci
         ON ci.controle_codigo = ct.controle_codigo
        AND ci.aplicacao_id    = p_aplicacao_id
  GROUP BY ct.topico_id
),

-- Passo 6: base unificada por tópico
base AS (
  SELECT
    t.id                                                AS topico_id,
    t.codigo                                            AS topico_codigo,
    t.nome                                              AS topico_nome,
    COALESCE(gc.grav_media, 0)                          AS gravidade_media,
    COALESCE(gc.grav_classe, 1)::smallint               AS grav_classe,
    COALESCE(p.prob_classe,  1)::smallint               AS prob_classe,
    COALESCE(cc2.n_total,    0)                         AS n_controles_total,
    COALESCE(cc2.n_implantados, 0)                      AS n_controles_implantados
  FROM drps.topicos t
  LEFT JOIN grav_classificada gc ON gc.topico_id = t.id
  LEFT JOIN prob               p  ON p.topico_id  = t.id
  LEFT JOIN ctrl_contagem      cc2 ON cc2.topico_id = t.id
  WHERE t.versao_instrumento = 1 AND t.ativo = true
),

-- Passo 7: nível de risco (matriz Gravidade × Probabilidade) e cobertura
scored AS (
  SELECT
    *,
    CASE
      WHEN (grav_classe + prob_classe) <= 3 THEN 1
      WHEN (grav_classe + prob_classe) =  4 THEN 2
      WHEN (grav_classe + prob_classe) =  5 THEN 3
      ELSE 4
    END::smallint AS nivel_risco,
    ROUND(
      CASE WHEN n_controles_total = 0 THEN 0
           ELSE n_controles_implantados::numeric / n_controles_total * 100
      END, 1
    ) AS cobertura_pct
  FROM base
)

SELECT
  topico_id,
  topico_codigo,
  topico_nome,
  gravidade_media,
  grav_classe,
  prob_classe,
  nivel_risco,
  CASE nivel_risco
    WHEN 1 THEN 'Baixo'
    WHEN 2 THEN 'Médio'
    WHEN 3 THEN 'Alto'
    ELSE        'Crítico'
  END AS nivel_label,
  n_controles_total,
  n_controles_implantados,
  cobertura_pct,

  -- Recomendação
  CASE
    WHEN nivel_risco = 4                                          THEN 'implantar'
    WHEN nivel_risco = 3 AND n_controles_implantados = 0         THEN 'implantar'
    WHEN nivel_risco = 3 AND n_controles_implantados > 0         THEN 'melhorar'
    WHEN nivel_risco = 2 AND cobertura_pct < 50                  THEN 'melhorar'
    ELSE                                                               'manter'
  END AS recomendacao,

  -- Texto explicativo personalizado
  CASE
    WHEN nivel_risco = 4 THEN
      'Risco Crítico identificado em "' || topico_nome || '". '
      || n_controles_implantados || ' de ' || n_controles_total
      || ' controles relacionados implantados (' || cobertura_pct
      || '%). Implantação urgente de medidas preventivas e interventivas é necessária.'

    WHEN nivel_risco = 3 AND n_controles_implantados = 0 THEN
      'Risco Alto identificado em "' || topico_nome
      || '" sem controles relacionados implantados. '
      || 'Implantação imediata de medidas de controle e ações interventivas é necessária.'

    WHEN nivel_risco = 3 AND n_controles_implantados > 0 THEN
      'Risco Alto em "' || topico_nome || '". '
      || n_controles_implantados || ' de ' || n_controles_total
      || ' controles implantados (' || cobertura_pct
      || '%). Recomenda-se ampliar controles e implementar ações interventivas.'

    WHEN nivel_risco = 2 AND cobertura_pct < 50 THEN
      'Risco Médio em "' || topico_nome || '" com cobertura de controles abaixo de 50% ('
      || cobertura_pct || '%). Recomenda-se implantar os controles ainda ausentes.'

    WHEN nivel_risco = 2 THEN
      'Risco Médio em "' || topico_nome || '" com ' || cobertura_pct
      || '% de cobertura de controles. Monitorar e fortalecer as medidas já implantadas.'

    ELSE
      'Risco Baixo em "' || topico_nome || '". '
      || n_controles_implantados || ' controle(s) implantado(s) (' || cobertura_pct
      || '%). Manter e monitorar continuamente.'
  END AS texto_recomendacao

FROM scored
ORDER BY nivel_risco DESC, grav_classe DESC, topico_codigo;
$$;

GRANT EXECUTE ON FUNCTION drps.fn_recomendacoes_inteligentes(uuid) TO authenticated;

COMMIT;

-- =============================================================================
--  Verificação pós-execução (rodar manualmente após o COMMIT):
--    SELECT COUNT(*) FROM drps.controles_catalogo;      -- esperado: 23
--    SELECT COUNT(*) FROM drps.acoes_sugeridas;         -- esperado: 26
--    SELECT COUNT(*) FROM drps.controle_acao_relacao;   -- esperado: ~142
--    SELECT COUNT(*) FROM drps.empresa_controles;       -- dados migrados
--
--    -- Teste da função (substituir pelo ID real):
--    SELECT topico_codigo, nivel_label, recomendacao, texto_recomendacao
--      FROM drps.fn_recomendacoes_inteligentes('seu-aplicacao-id-aqui');
-- =============================================================================
