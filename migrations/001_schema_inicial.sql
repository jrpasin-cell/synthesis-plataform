-- =============================================================================
--  SYNTHESIS Platform — Migration 001: Schema Inicial
--  PostgreSQL 15+ / Supabase
--
--  Cria os schemas core e drps, tabelas, indexes, triggers, e popula
--  o instrumento DRPS v1 (13 tópicos + 50 questões).
-- =============================================================================

BEGIN;

-- ─────── EXTENSIONS ─────────────────────────────────────────────────────────
CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "citext";

-- ─────── SCHEMAS ────────────────────────────────────────────────────────────
CREATE SCHEMA IF NOT EXISTS core;
CREATE SCHEMA IF NOT EXISTS drps;
CREATE SCHEMA IF NOT EXISTS canal;   -- placeholder
CREATE SCHEMA IF NOT EXISTS imgl;    -- placeholder

-- ─────── TRIGGER UTILITÁRIA ─────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION core.set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.atualizada_em := NOW();
  RETURN NEW;
END $$;

-- =============================================================================
--  CORE
-- =============================================================================

CREATE TABLE core.empresas (
  id                 uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  razao_social       text        NOT NULL,
  cnpj_digits        varchar(14) NOT NULL UNIQUE,
  cnpj_formatado     varchar(18) NOT NULL,
  endereco           jsonb,
  celular            varchar(15),
  segmento           text        NOT NULL,
  segmento_outro     text,
  formato_contrato   smallint    NOT NULL CHECK (formato_contrato IN (1, 2)),
  status             text        NOT NULL DEFAULT 'ativa'
                                 CHECK (status IN ('ativa','pausada','arquivada')),
  slug               text        NOT NULL UNIQUE,
  criada_em          timestamptz NOT NULL DEFAULT NOW(),
  atualizada_em      timestamptz NOT NULL DEFAULT NOW(),
  criada_por         uuid        REFERENCES auth.users(id) ON DELETE SET NULL
);
CREATE INDEX empresas_status_idx ON core.empresas(status);
CREATE TRIGGER empresas_set_updated_at
  BEFORE UPDATE ON core.empresas
  FOR EACH ROW EXECUTE FUNCTION core.set_updated_at();

CREATE TABLE core.usuarios (
  id                 uuid        PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email              citext      NOT NULL UNIQUE,
  nome               text,
  celular            varchar(15),
  crp                varchar(20),
  role               text        NOT NULL
                                 CHECK (role IN ('admin_synthesis','psicologo','gestor','rh','visualizador')),
  ativo              boolean     NOT NULL DEFAULT true,
  criado_em          timestamptz NOT NULL DEFAULT NOW(),
  atualizada_em      timestamptz NOT NULL DEFAULT NOW()
);
CREATE INDEX usuarios_role_idx ON core.usuarios(role);
CREATE TRIGGER usuarios_set_updated_at
  BEFORE UPDATE ON core.usuarios
  FOR EACH ROW EXECUTE FUNCTION core.set_updated_at();

CREATE TABLE core.empresa_usuarios (
  id                 uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  empresa_id         uuid        NOT NULL REFERENCES core.empresas(id) ON DELETE CASCADE,
  usuario_id         uuid        NOT NULL REFERENCES core.usuarios(id) ON DELETE CASCADE,
  papel              text        NOT NULL
                                 CHECK (papel IN ('gestor_principal','rh','visualizador')),
  ativo              boolean     NOT NULL DEFAULT true,
  criado_em          timestamptz NOT NULL DEFAULT NOW(),
  UNIQUE (empresa_id, usuario_id, papel)
);
CREATE INDEX empresa_usuarios_empresa_idx ON core.empresa_usuarios(empresa_id);
CREATE INDEX empresa_usuarios_usuario_idx ON core.empresa_usuarios(usuario_id);

-- =============================================================================
--  DRPS
-- =============================================================================

CREATE TABLE drps.topicos (
  id                 uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  codigo             varchar(5)  NOT NULL,
  nome               text        NOT NULL,
  descricao          text,
  ordem              smallint    NOT NULL,
  versao_instrumento smallint    NOT NULL DEFAULT 1,
  ativo              boolean     NOT NULL DEFAULT true,
  UNIQUE (codigo, versao_instrumento)
);
CREATE INDEX topicos_versao_idx ON drps.topicos(versao_instrumento) WHERE ativo;

CREATE TABLE drps.questoes (
  id                 uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  codigo             varchar(5)  NOT NULL,
  topico_id          uuid        NOT NULL REFERENCES drps.topicos(id) ON DELETE RESTRICT,
  ordem_topico       smallint    NOT NULL,
  ordem_geral        smallint    NOT NULL,
  texto              text        NOT NULL,
  logica             char(1)     NOT NULL CHECK (logica IN ('D','I')),
  versao_instrumento smallint    NOT NULL DEFAULT 1,
  ativo              boolean     NOT NULL DEFAULT true,
  UNIQUE (codigo, versao_instrumento),
  UNIQUE (ordem_geral, versao_instrumento)
);
CREATE INDEX questoes_topico_idx ON drps.questoes(topico_id);

CREATE TABLE drps.aplicacoes (
  id                     uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  empresa_id             uuid        NOT NULL REFERENCES core.empresas(id) ON DELETE CASCADE,
  titulo                 text        NOT NULL DEFAULT 'DRPS',
  versao_instrumento     smallint    NOT NULL DEFAULT 1,
  status                 text        NOT NULL DEFAULT 'rascunho'
                                     CHECK (status IN ('rascunho','coletando','em_analise','finalizada','arquivada')),
  -- Coleta
  total_colaboradores    integer     CHECK (total_colaboradores IS NULL OR total_colaboradores > 0),
  data_inicio_coleta     date,
  data_fim_coleta        date,
  data_limite_coleta     date,
  status_coleta          text        NOT NULL DEFAULT 'aberta'
                                     CHECK (status_coleta IN ('aberta','encerrada_automatico','encerrada_manual')),
  data_finalizacao       timestamptz,
  link_publico_token     text        UNIQUE,
  responsavel_tecnico_id uuid        REFERENCES core.usuarios(id) ON DELETE SET NULL,
  observacoes            text,
  criada_em              timestamptz NOT NULL DEFAULT NOW(),
  atualizada_em          timestamptz NOT NULL DEFAULT NOW()
);
CREATE INDEX aplicacoes_empresa_idx       ON drps.aplicacoes(empresa_id);
CREATE INDEX aplicacoes_status_idx        ON drps.aplicacoes(status);
CREATE INDEX aplicacoes_status_coleta_idx ON drps.aplicacoes(status_coleta);
CREATE INDEX aplicacoes_token_idx         ON drps.aplicacoes(link_publico_token)
  WHERE link_publico_token IS NOT NULL;
CREATE TRIGGER aplicacoes_set_updated_at
  BEFORE UPDATE ON drps.aplicacoes
  FOR EACH ROW EXECUTE FUNCTION core.set_updated_at();

CREATE TABLE drps.setores (
  id                  uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  aplicacao_id        uuid        NOT NULL REFERENCES drps.aplicacoes(id) ON DELETE CASCADE,
  nome                text        NOT NULL,
  descricao           text,
  total_colaboradores integer,
  ordem               smallint    NOT NULL DEFAULT 0,
  criado_em           timestamptz NOT NULL DEFAULT NOW(),
  UNIQUE (aplicacao_id, nome)
);
CREATE INDEX setores_aplicacao_idx ON drps.setores(aplicacao_id);

CREATE TABLE drps.respostas (
  id                 uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  aplicacao_id       uuid        NOT NULL REFERENCES drps.aplicacoes(id) ON DELETE CASCADE,
  setor_id           uuid        NOT NULL REFERENCES drps.setores(id)    ON DELETE RESTRICT,
  cargo              text        NOT NULL,
  versao_instrumento smallint    NOT NULL DEFAULT 1,
  respostas          jsonb       NOT NULL,
  metadata           jsonb,
  ip_hash            text,
  enviada_em         timestamptz NOT NULL DEFAULT NOW(),
  CHECK (jsonb_typeof(respostas) = 'object')
);
CREATE INDEX respostas_aplicacao_idx       ON drps.respostas(aplicacao_id);
CREATE INDEX respostas_setor_idx           ON drps.respostas(setor_id);
CREATE INDEX respostas_aplicacao_setor_idx ON drps.respostas(aplicacao_id, setor_id);
CREATE INDEX respostas_jsonb_gin           ON drps.respostas USING GIN (respostas);

-- ─────── Trigger: auto-encerramento da coleta ──────────────────────────────
-- Quando o número de respostas atingir total_colaboradores, status_coleta vira
-- 'encerrada_automatico'. Encerramento manual pelo psicólogo também é possível
-- (UPDATE direto setando status_coleta = 'encerrada_manual').
CREATE OR REPLACE FUNCTION drps.fn_auto_encerrar_coleta()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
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

CREATE TRIGGER respostas_auto_encerrar_coleta
  AFTER INSERT ON drps.respostas
  FOR EACH ROW EXECUTE FUNCTION drps.fn_auto_encerrar_coleta();

-- Trigger adicional: bloqueia INSERT de respostas se a coleta não estiver 'aberta'.
CREATE OR REPLACE FUNCTION drps.fn_bloquear_resposta_coleta_fechada()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_status text;
BEGIN
  SELECT status_coleta INTO v_status
    FROM drps.aplicacoes
   WHERE id = NEW.aplicacao_id;

  IF v_status IS DISTINCT FROM 'aberta' THEN
    RAISE EXCEPTION 'Coleta encerrada (status_coleta=%); resposta não aceita.', v_status
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END $$;

CREATE TRIGGER respostas_bloquear_se_coleta_fechada
  BEFORE INSERT ON drps.respostas
  FOR EACH ROW EXECUTE FUNCTION drps.fn_bloquear_resposta_coleta_fechada();

CREATE TABLE drps.avaliacoes_probabilidade (
  id                   uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  aplicacao_id         uuid        NOT NULL REFERENCES drps.aplicacoes(id) ON DELETE CASCADE,
  setor_id             uuid        NOT NULL REFERENCES drps.setores(id)    ON DELETE CASCADE,
  topico_id            uuid        NOT NULL REFERENCES drps.topicos(id)    ON DELETE RESTRICT,
  classificacao        smallint    NOT NULL CHECK (classificacao BETWEEN 1 AND 3),
  respostas_criterios  jsonb,
  fontes_geradoras     text,
  justificativa        text,
  avaliada_por         uuid        NOT NULL REFERENCES core.usuarios(id) ON DELETE RESTRICT,
  avaliada_em          timestamptz NOT NULL DEFAULT NOW(),
  atualizada_em        timestamptz NOT NULL DEFAULT NOW(),
  UNIQUE (aplicacao_id, setor_id, topico_id)
);
CREATE INDEX avaliacoes_aplicacao_idx    ON drps.avaliacoes_probabilidade(aplicacao_id);
CREATE INDEX avaliacoes_setor_topico_idx ON drps.avaliacoes_probabilidade(setor_id, topico_id);
CREATE TRIGGER avaliacoes_set_updated_at
  BEFORE UPDATE ON drps.avaliacoes_probabilidade
  FOR EACH ROW EXECUTE FUNCTION core.set_updated_at();

CREATE TABLE drps.planos_acao (
  id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  aplicacao_id    uuid        NOT NULL REFERENCES drps.aplicacoes(id) ON DELETE CASCADE,
  topico_id       uuid        REFERENCES drps.topicos(id) ON DELETE SET NULL,
  setor_id        uuid        REFERENCES drps.setores(id) ON DELETE SET NULL,
  titulo          text        NOT NULL,
  descricao       text,
  responsavel_id  uuid        REFERENCES core.usuarios(id) ON DELETE SET NULL,
  prazo           date,
  prioridade      smallint    NOT NULL DEFAULT 2 CHECK (prioridade BETWEEN 1 AND 3),
  status          text        NOT NULL DEFAULT 'pendente'
                              CHECK (status IN ('pendente','em_andamento','concluida','cancelada')),
  evidencias      jsonb,
  criada_em       timestamptz NOT NULL DEFAULT NOW(),
  atualizada_em   timestamptz NOT NULL DEFAULT NOW(),
  concluida_em    timestamptz
);
CREATE INDEX planos_aplicacao_idx ON drps.planos_acao(aplicacao_id);
CREATE INDEX planos_status_idx    ON drps.planos_acao(status);
CREATE INDEX planos_topico_idx    ON drps.planos_acao(topico_id);
CREATE INDEX planos_setor_idx     ON drps.planos_acao(setor_id);
CREATE TRIGGER planos_set_updated_at
  BEFORE UPDATE ON drps.planos_acao
  FOR EACH ROW EXECUTE FUNCTION core.set_updated_at();

-- =============================================================================
--  SEEDS — Instrumento DRPS v1 (13 tópicos)
-- =============================================================================

INSERT INTO drps.topicos (codigo, nome, ordem) VALUES
  ('T01', 'Assédio de qualquer natureza no trabalho',                1),
  ('T02', 'Falta de suporte/apoio no trabalho',                      2),
  ('T03', 'Má gestão de mudanças organizacionais',                   3),
  ('T04', 'Baixa clareza de papel/função',                           4),
  ('T05', 'Baixas recompensas e reconhecimento',                     5),
  ('T06', 'Baixo controle no trabalho / Falta de autonomia',         6),
  ('T07', 'Baixa justiça organizacional',                            7),
  ('T08', 'Eventos violentos ou traumáticos',                        8),
  ('T09', 'Baixa demanda no trabalho (Subcarga)',                    9),
  ('T10', 'Excesso de demandas no trabalho (Sobrecarga)',           10),
  ('T11', 'Maus relacionamentos no local de trabalho',              11),
  ('T12', 'Trabalho em condições de difícil comunicação',           12),
  ('T13', 'Trabalho remoto e isolado',                              13);

-- =============================================================================
--  SEEDS — Instrumento DRPS v1 (50 questões)
--  Texto extraído da aba "Escala" do drps-corrigido.xlsx
-- =============================================================================

WITH t AS (
  SELECT id, codigo FROM drps.topicos WHERE versao_instrumento = 1
)
INSERT INTO drps.questoes (codigo, topico_id, ordem_topico, ordem_geral, texto, logica) VALUES
  -- T01 — Assédio (5)
  ('Q01', (SELECT id FROM t WHERE codigo='T01'), 1,  1,
   'Você já presenciou ou sofreu comentários ofensivos, piadas ou insinuações inadequadas no ambiente de trabalho?', 'D'),
  ('Q02', (SELECT id FROM t WHERE codigo='T01'), 2,  2,
   'Você se sente à vontade para relatar situações de assédio moral ou sexual na empresa sem medo de represálias?', 'I'),
  ('Q03', (SELECT id FROM t WHERE codigo='T01'), 3,  3,
   'Existe um canal seguro e sigiloso para denunciar assédio na empresa?', 'I'),
  ('Q04', (SELECT id FROM t WHERE codigo='T01'), 4,  4,
   'Há casos conhecidos de assédio moral ou sexual que não foram devidamente investigados ou punidos?', 'D'),
  ('Q05', (SELECT id FROM t WHERE codigo='T01'), 5,  5,
   'O RH e os gestores demonstram comprometimento real com a prevenção do assédio?', 'I'),

  -- T02 — Falta de suporte (5, todas invertidas)
  ('Q06', (SELECT id FROM t WHERE codigo='T02'), 1,  6,
   'Você sente que pode contar com seus colegas em momentos de dificuldade?', 'I'),
  ('Q07', (SELECT id FROM t WHERE codigo='T02'), 2,  7,
   'Existe apoio da liderança para lidar com desafios relacionados ao trabalho?', 'I'),
  ('Q08', (SELECT id FROM t WHERE codigo='T02'), 3,  8,
   'O RH está presente e atuante quando surgem conflitos ou dificuldades no trabalho?', 'I'),
  ('Q09', (SELECT id FROM t WHERE codigo='T02'), 4,  9,
   'Os gestores promovem um ambiente saudável e respeitoso?', 'I'),
  ('Q10', (SELECT id FROM t WHERE codigo='T02'), 5, 10,
   'Você sente que pode expressar suas dificuldades no trabalho sem ser julgado(a)?', 'I'),

  -- T03 — Má gestão de mudanças (4)
  ('Q11', (SELECT id FROM t WHERE codigo='T03'), 1, 11,
   'Mudanças organizacionais impactaram negativamente seu sentimento de segurança no trabalho?', 'D'),
  ('Q12', (SELECT id FROM t WHERE codigo='T03'), 2, 12,
   'Há comunicação clara sobre mudanças que afetam a empresa ou os trabalhadores?', 'I'),
  ('Q13', (SELECT id FROM t WHERE codigo='T03'), 3, 13,
   'Você já sentiu que seu emprego estava ameaçado sem explicações claras durante períodos de mudança?', 'D'),
  ('Q14', (SELECT id FROM t WHERE codigo='T03'), 4, 14,
   'Existe transparência na comunicação da empresa durante processos de mudança?', 'I'),

  -- T04 — Baixa clareza de papel (4, todas invertidas)
  ('Q15', (SELECT id FROM t WHERE codigo='T04'), 1, 15,
   'Você recebe instruções claras sobre suas responsabilidades no trabalho?', 'I'),
  ('Q16', (SELECT id FROM t WHERE codigo='T04'), 2, 16,
   'A comunicação da empresa ajuda você a entender o que é esperado do seu trabalho?', 'I'),
  ('Q17', (SELECT id FROM t WHERE codigo='T04'), 3, 17,
   'A comunicação entre equipes e setores contribui para a clareza das suas tarefas?', 'I'),
  ('Q18', (SELECT id FROM t WHERE codigo='T04'), 4, 18,
   'Você se sente confortável para pedir esclarecimentos quando não entende suas funções ou prioridades?', 'I'),

  -- T05 — Baixas recompensas (3)
  ('Q19', (SELECT id FROM t WHERE codigo='T05'), 1, 19,
   'Você sente que seu esforço e desempenho são reconhecidos pela liderança?', 'I'),
  ('Q20', (SELECT id FROM t WHERE codigo='T05'), 2, 20,
   'Você recebe feedback construtivo sobre o seu trabalho com regularidade?', 'I'),
  ('Q21', (SELECT id FROM t WHERE codigo='T05'), 3, 21,
   'Você já se sentiu desmotivado(a) por falta de reconhecimento no trabalho?', 'D'),

  -- T06 — Baixo controle / autonomia (4)
  ('Q22', (SELECT id FROM t WHERE codigo='T06'), 1, 22,
   'Você tem liberdade para tomar decisões sobre como executar suas tarefas diárias?', 'I'),
  ('Q23', (SELECT id FROM t WHERE codigo='T06'), 2, 23,
   'A empresa confia na sua capacidade de organizar e gerenciar o próprio trabalho?', 'I'),
  ('Q24', (SELECT id FROM t WHERE codigo='T06'), 3, 24,
   'O excesso de controle ou burocracia interfere no seu desempenho?', 'D'),
  ('Q25', (SELECT id FROM t WHERE codigo='T06'), 4, 25,
   'Existe excesso de supervisão que impacte negativamente sua produtividade ou bem-estar?', 'D'),

  -- T07 — Baixa justiça organizacional (4)
  ('Q26', (SELECT id FROM t WHERE codigo='T07'), 1, 26,
   'Você acha justas e claras as formas que a empresa usa para avaliar o seu trabalho?', 'I'),
  ('Q27', (SELECT id FROM t WHERE codigo='T07'), 2, 27,
   'Você sente que há igualdade no reconhecimento entre diferentes áreas ou equipes?', 'I'),
  ('Q28', (SELECT id FROM t WHERE codigo='T07'), 3, 28,
   'Você sente que há transparência nas decisões de desligamento na empresa?', 'I'),
  ('Q29', (SELECT id FROM t WHERE codigo='T07'), 4, 29,
   'Você já presenciou casos de demissões injustas?', 'D'),

  -- T08 — Eventos violentos/traumáticos (3, todas diretas)
  ('Q30', (SELECT id FROM t WHERE codigo='T08'), 1, 30,
   'Você já vivenciou ou presenciou alguma situação de violência grave no trabalho (como agressão física, ameaça séria ou ataque verbal intenso)?', 'D'),
  ('Q31', (SELECT id FROM t WHERE codigo='T08'), 2, 31,
   'Você já passou por algum evento grave no trabalho (como acidente sério, situação de risco extremo ou episódio muito impactante)?', 'D'),
  ('Q32', (SELECT id FROM t WHERE codigo='T08'), 3, 32,
   'Alguma situação vivida no trabalho já foi tão marcante que deixou medo, choque ou forte abalo emocional?', 'D'),

  -- T09 — Subcarga (4, todas diretas)
  ('Q33', (SELECT id FROM t WHERE codigo='T09'), 1, 33,
   'Você sente que, na maior parte do tempo, tem pouco trabalho a realizar durante sua jornada?', 'D'),
  ('Q34', (SELECT id FROM t WHERE codigo='T09'), 2, 34,
   'Você costuma ficar com tempo ocioso no trabalho por falta de tarefas ou demandas claras?', 'D'),
  ('Q35', (SELECT id FROM t WHERE codigo='T09'), 3, 35,
   'Você sente que suas habilidades ou conhecimentos são pouco utilizados no seu trabalho?', 'D'),
  ('Q36', (SELECT id FROM t WHERE codigo='T09'), 4, 36,
   'Seu trabalho costuma ser pouco desafiador ou repetitivo a ponto de gerar desânimo?', 'D'),

  -- T10 — Sobrecarga (4)
  ('Q37', (SELECT id FROM t WHERE codigo='T10'), 1, 37,
   'Você sente que sua carga de trabalho diária é maior do que consegue realizar dentro do horário normal?', 'D'),
  ('Q38', (SELECT id FROM t WHERE codigo='T10'), 2, 38,
   'Você frequentemente precisa fazer horas extras ou levar trabalho para casa?', 'D'),
  ('Q39', (SELECT id FROM t WHERE codigo='T10'), 3, 39,
   'Você já teve sintomas físicos ou emocionais (como exaustão, ansiedade ou insônia) devido ao excesso de trabalho?', 'D'),
  ('Q40', (SELECT id FROM t WHERE codigo='T10'), 4, 40,
   'A equipe é dimensionada corretamente para a demanda de trabalho existente?', 'I'),

  -- T11 — Maus relacionamentos (3)
  ('Q41', (SELECT id FROM t WHERE codigo='T11'), 1, 41,
   'Você já evitou colegas ou superiores por causa de desentendimentos frequentes?', 'D'),
  ('Q42', (SELECT id FROM t WHERE codigo='T11'), 2, 42,
   'Você percebe rivalidade excessiva ou desnecessária entre colegas ou setores?', 'D'),
  ('Q43', (SELECT id FROM t WHERE codigo='T11'), 3, 43,
   'Conflitos no trabalho costumam ser resolvidos de forma justa?', 'I'),

  -- T12 — Difícil comunicação (4)
  ('Q44', (SELECT id FROM t WHERE codigo='T12'), 1, 44,
   'Você trabalha em condições (como turnos diferentes, trabalho externo ou distância física) que dificultam a comunicação no trabalho?', 'D'),
  ('Q45', (SELECT id FROM t WHERE codigo='T12'), 2, 45,
   'A distância física entre você e sua equipe ou liderança dificulta a troca de informações?', 'D'),
  ('Q46', (SELECT id FROM t WHERE codigo='T12'), 3, 46,
   'Você já teve dificuldade para receber informações importantes no momento certo por causa da organização do trabalho?', 'D'),
  ('Q47', (SELECT id FROM t WHERE codigo='T12'), 4, 47,
   'Você tem acesso fácil aos meios necessários para se comunicar com colegas e liderança durante o trabalho?', 'I'),

  -- T13 — Trabalho remoto e isolado (3)
  ('Q48', (SELECT id FROM t WHERE codigo='T13'), 1, 48,
   'Você trabalha grande parte do tempo de forma remota ou sozinho(a), com pouco contato presencial com colegas ou liderança?', 'D'),
  ('Q49', (SELECT id FROM t WHERE codigo='T13'), 2, 49,
   'Você sente que o trabalho remoto ou isolado faz com que se sinta distante da equipe ou da empresa?', 'D'),
  ('Q50', (SELECT id FROM t WHERE codigo='T13'), 3, 50,
   'Se Você trabalha de forma remota ou isolada, você sente que recebe apoio e acompanhamento adequados da empresa?', 'I');

COMMIT;

-- =============================================================================
--  Verificação pós-execução (rodar manualmente após o COMMIT):
--    SELECT codigo, COUNT(*) FROM drps.questoes GROUP BY codigo;       -- 50 linhas
--    SELECT t.codigo, COUNT(q.id) FROM drps.topicos t
--      LEFT JOIN drps.questoes q ON q.topico_id = t.id
--      GROUP BY t.codigo ORDER BY t.codigo;
--    -- Esperado: T01=5, T02=5, T03=4, T04=4, T05=3, T06=4, T07=4,
--    --           T08=3, T09=4, T10=4, T11=3, T12=4, T13=3 (total 50)
-- =============================================================================
