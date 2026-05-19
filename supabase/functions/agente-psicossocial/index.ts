import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

const ANTHROPIC_URL = 'https://api.anthropic.com/v1/messages'
const MODELO = 'claude-sonnet-4-5'
const VERSAO_PROMPT = 'v1.0'

// ─── helpers ──────────────────────────────────────────────────────────────────

function gravidadeLabel(score: number): string {
  if (score <= 1.66) return 'Baixa'
  if (score <= 2.32) return 'Média'
  return 'Alta'
}

function probLabel(n: number): string {
  return ['', 'Baixa', 'Média', 'Alta'][n] ?? 'N/A'
}

function sseEvent(data: unknown): Uint8Array {
  return new TextEncoder().encode(`data: ${JSON.stringify(data)}\n\n`)
}

// Escapa caracteres de controle literais que aparecem dentro de strings JSON
// (Claude às vezes insere \n reais em vez de \\n ao gerar JSON em streaming).
function cleanJsonStrings(s: string): string {
  let out = '', inStr = false, esc = false
  for (let i = 0; i < s.length; i++) {
    const c = s[i]
    if (esc)                { out += c; esc = false; continue }
    if (c === '\\' && inStr) { out += c; esc = true;  continue }
    if (c === '"')            { inStr = !inStr; out += c; continue }
    if (inStr) {
      if (c === '\n') { out += '\\n'; continue }
      if (c === '\r') { out += '\\r'; continue }
      if (c === '\t') { out += '\\t'; continue }
    }
    out += c
  }
  return out
}

// Extrai o primeiro objeto JSON válido do texto, mesmo que venha dentro de
// bloco markdown. Usa balanceamento de chaves + limpeza de caracteres literais.
function extractJson(raw: string): unknown {
  const text = raw.trim()

  // Tentativa 1: parse direto
  try { return JSON.parse(text) } catch { /* continue */ }

  // Tentativa 2: balanceamento de chaves, depois tenta limpeza se necessário
  const start = text.indexOf('{')
  if (start !== -1) {
    let depth = 0, inStr = false, esc = false, end = -1
    for (let i = start; i < text.length; i++) {
      const c = text[i]
      if (esc)                { esc = false; continue }
      if (c === '\\' && inStr) { esc = true;  continue }
      if (c === '"')            { inStr = !inStr; continue }
      if (inStr)                continue
      if (c === '{') depth++
      else if (c === '}') { if (--depth === 0) { end = i; break } }
    }
    if (end !== -1) {
      const candidate = text.slice(start, end + 1)
      try { return JSON.parse(candidate) } catch { /* continue */ }
      try { return JSON.parse(cleanJsonStrings(candidate)) } catch { /* continue */ }
    }
  }

  throw new Error('Agente não retornou JSON válido. Prévia: ' + text.slice(0, 300))
}

// Chama Anthropic com streaming e encaminha pings via writer para manter
// a conexão cliente viva. Retorna o JSON completo ao final.
async function callClaudeStreaming(
  system: string,
  user: string,
  writer: WritableStreamDefaultWriter<Uint8Array>,
): Promise<unknown> {
  const resp = await fetch(ANTHROPIC_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-api-key': Deno.env.get('ANTHROPIC_API_KEY')!,
      'anthropic-version': '2023-06-01',
      'anthropic-beta': 'output-128k-2025-02-19',
    },
    body: JSON.stringify({
      model: MODELO,
      max_tokens: 16000,
      stream: true,
      system,
      messages: [{ role: 'user', content: user }],
    }),
  })

  if (!resp.ok) {
    const err = await resp.text()
    throw new Error(`Anthropic API ${resp.status}: ${err}`)
  }

  const reader = resp.body!.getReader()
  const decoder = new TextDecoder()
  let fullText = ''
  let buffer = ''

  while (true) {
    const { done, value } = await reader.read()
    if (done) break
    buffer += decoder.decode(value, { stream: true })
    const lines = buffer.split('\n')
    buffer = lines.pop() ?? ''
    for (const line of lines) {
      if (!line.startsWith('data: ')) continue
      const payload = line.slice(6).trim()
      if (payload === '[DONE]') continue
      try {
        const evt = JSON.parse(payload)
        if (evt.type === 'content_block_delta' && evt.delta?.type === 'text_delta') {
          fullText += evt.delta.text
          // Envia ping a cada chunk — mantém idle timeout do cliente afastado
          await writer.write(sseEvent({ type: 'ping' }))
        }
      } catch (e) {
        if (e instanceof SyntaxError) continue
        throw e
      }
    }
  }

  return extractJson(fullText)
}

// ─── handler ──────────────────────────────────────────────────────────────────

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })

  let body: { aplicacao_id?: string; setor_id?: string; modo?: string }
  try { body = await req.json() } catch {
    return new Response(JSON.stringify({ error: 'Body JSON inválido' }), {
      status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' }
    })
  }

  const { aplicacao_id, setor_id, modo = 'ambos' } = body
  if (!aplicacao_id || !setor_id) {
    return new Response(JSON.stringify({ error: 'aplicacao_id e setor_id são obrigatórios' }), {
      status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' }
    })
  }

  // Cria stream SSE — retorna ao cliente imediatamente, processamento ocorre
  // enquanto chunks fluem de volta, evitando o idle timeout de 150s.
  const { readable, writable } = new TransformStream<Uint8Array, Uint8Array>()
  const writer = writable.getWriter()

  const process = async () => {
    try {
      const sb = createClient(
        Deno.env.get('SUPABASE_URL')!,
        Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
        { auth: { persistSession: false } }
      )

      // Extrair user_id do JWT para rastreabilidade (gerado_por)
      let gerado_por: string | null = null
      const authHeader = req.headers.get('Authorization')
      if (authHeader?.startsWith('Bearer ')) {
        try {
          const payload = JSON.parse(atob(authHeader.slice(7).split('.')[1]))
          gerado_por = payload.sub ?? null
        } catch { /* JWT inválido — gerado_por fica null */ }
      }

      await writer.write(sseEvent({ type: 'status', message: 'Buscando dados...' }))

      const { data: aplicacao, error: eApl } = await sb.schema('drps').from('aplicacoes')
        .select('empresa_id, versao_instrumento').eq('id', aplicacao_id).single()
      if (eApl) throw new Error('Aplicação não encontrada: ' + eApl.message)

      const { data: empresa, error: eEmp } = await sb.schema('core').from('empresas')
        .select('razao_social, segmento, porte_empresa, regime_predominante')
        .eq('id', aplicacao.empresa_id).single()
      if (eEmp) throw new Error('Empresa não encontrada: ' + eEmp.message)

      const { data: setor, error: eSet } = await sb.schema('drps').from('setores')
        .select('nome, total_colaboradores').eq('id', setor_id).single()
      if (eSet) throw new Error('Setor não encontrado: ' + eSet.message)

      const [{ data: questoes, error: eQ }, { data: topicos, error: eT }] = await Promise.all([
        sb.schema('drps').from('questoes')
          .select('codigo, topico_id, logica')
          .eq('versao_instrumento', aplicacao.versao_instrumento).eq('ativo', true),
        sb.schema('drps').from('topicos')
          .select('id, codigo, nome')
          .eq('versao_instrumento', aplicacao.versao_instrumento).eq('ativo', true).order('ordem'),
      ])
      if (eQ) throw new Error('Questões: ' + eQ.message)
      if (eT) throw new Error('Tópicos: ' + eT.message)

      const [
        { data: respostas },
        { data: avaliacoes },
        { data: indicadores },
        { data: controles },
        { data: caracterizacao },
      ] = await Promise.all([
        sb.schema('drps').from('respostas').select('respostas')
          .eq('aplicacao_id', aplicacao_id).eq('setor_id', setor_id),
        sb.schema('drps').from('avaliacoes_probabilidade')
          .select('topico_id, classificacao, justificativa')
          .eq('aplicacao_id', aplicacao_id).eq('setor_id', setor_id),
        sb.schema('drps').from('indicadores_saude_ocupacional').select('*')
          .eq('aplicacao_id', aplicacao_id).eq('setor_id', setor_id).maybeSingle(),
        sb.schema('drps').from('empresa_controles')
          .select('controles_catalogo(codigo, nome)').eq('aplicacao_id', aplicacao_id),
        sb.schema('drps').from('caracterizacoes_setor')
          .select('processos_ambientes, atividades')
          .eq('aplicacao_id', aplicacao_id).eq('setor_id', setor_id).maybeSingle(),
      ])

      // Escores por tópico
      const escores: Record<string, number> = {}
      for (const topico of topicos!) {
        const qsT = questoes!.filter(q => q.topico_id === topico.id)
        const valores: number[] = []
        for (const r of respostas ?? []) {
          for (const q of qsT) {
            const v = r.respostas[q.codigo]
            if (v !== null && v !== undefined) {
              valores.push(q.logica === 'I' ? 4 - Number(v) : Number(v))
            }
          }
        }
        if (valores.length > 0)
          escores[topico.id] = valores.reduce((a, b) => a + b, 0) / valores.length
      }

      const topicoMap = Object.fromEntries(topicos!.map(t => [t.id, t]))
      const segStr = [empresa.segmento, empresa.porte_empresa, empresa.regime_predominante]
        .filter(Boolean).join(' · ')

      const escoresStr = topicos!.map(t => {
        const s = escores[t.id]
        return s !== undefined
          ? `${t.codigo} — ${t.nome}: ${s.toFixed(2)} (${gravidadeLabel(s)})`
          : `${t.codigo} — ${t.nome}: sem dados`
      }).join('\n')

      const avaliacoesStr = (avaliacoes ?? []).map(a => {
        const t = topicoMap[a.topico_id]
        return `${t?.codigo ?? '?'} — ${t?.nome ?? '?'}: Prob ${probLabel(a.classificacao)} | ${a.justificativa ?? 'Sem justificativa'}`
      }).join('\n') || 'Avaliação qualitativa não preenchida'

      const isoStr = indicadores ? [
        `Afastamentos: ${indicadores.b1_quantidade ?? 'N/A'} | CID: ${indicadores.b1_cid10 ?? 'N/A'} | S-2210: ${indicadores.b1_registro_s2210 ?? 'N/A'}`,
        `Atestados: CID ${indicadores.b2_cid_predominante ?? 'N/A'} | Padrão: ${indicadores.b2_padrao ?? 'N/A'} | Qtd: ${indicadores.b2_quantidade ?? 'N/A'}`,
        `CAT: ${indicadores.b3_quantidade ?? 'N/A'} | Natureza: ${indicadores.b3_natureza ?? 'N/A'} | S-2210: ${indicadores.b3_s2210_enviado ?? 'N/A'}`,
        `PCMSO atualizado: ${indicadores.b4_pcmso_atualizado ?? 'N/A'} | S-2220: ${indicadores.b4_s2220_enviado ?? 'N/A'}`,
        `S-2240 coerente: ${indicadores.b5_coerente_s2240 ?? 'N/A'} | Divergências: ${indicadores.b5_divergencias ?? 'Nenhuma'}`,
        `Observação avaliador: ${indicadores.observacao_avaliador ?? 'Nenhuma'}`,
      ].join('\n') : 'Indicadores de saúde ocupacional não preenchidos'

      const controlesStr = (controles ?? [])
        .map((c: any) => c.controles_catalogo?.nome).filter(Boolean).join(', ') || 'Nenhum declarado'

      const contexto = [
        `EMPRESA: ${empresa.razao_social} | Segmento: ${segStr} | Colaboradores: ${empresa.total_colaboradores ?? 'N/A'}`,
        `SETOR ANALISADO: ${setor.nome} | Colaboradores no setor: ${setor.total_colaboradores ?? 'N/A'}`,
        `PROCESSOS E AMBIENTES: ${caracterizacao?.processos_ambientes ?? 'Não caracterizado'}`,
        `ATIVIDADES: ${caracterizacao?.atividades ?? 'Não caracterizado'}`,
        '', 'ESCORES DRPS (escala 0-4, limiares: Baixa≤1,66 | Média>1,66≤2,32 | Alta>2,32):', escoresStr,
        '', 'AVALIAÇÃO QUALITATIVA DE PROBABILIDADE (pela psicóloga):', avaliacoesStr,
        '', 'INDICADORES DE SAÚDE OCUPACIONAL:', isoStr,
        '', 'CONTROLES PSICOSSOCIAIS JÁ IMPLANTADOS:', controlesStr,
      ].join('\n')

      // ── Agente de Psicologia ────────────────────────────────────────────────
      let resultadoPsicologia: unknown = null
      if (modo === 'psicologia' || modo === 'ambos') {
        await writer.write(sseEvent({ type: 'status', message: 'Agente de Psicologia processando...' }))
        const systemPsico = `Você é um psicólogo organizacional especialista em psicodinâmica do trabalho e gestão de riscos psicossociais. Sua análise é técnica, rigorosa e fundamentada em evidências. Nunca usa termos clínicos individuais — a unidade de análise é sempre o grupo, o setor e o ambiente de trabalho.

Produza a análise técnica psicossocial EXCLUSIVAMENTE em JSON válido, sem texto antes ou depois.
Fundamente cada análise nos 9 frameworks: JD-R, Karasek, Siegrist, Warr, Dejours, Clot, Lazarus & Folkman, Bion, Schein/Seligman.

REGRAS OBRIGATÓRIAS:
- Unidade de análise: grupo, setor e ambiente — NUNCA o indivíduo
- Linguagem técnica e organizacional — sem termos clínicos individuais
- T09 Alto/Crítico: nenhum programa sugerido antes de reorganização estrutural
- Programas de saúde e palestras: sempre complementares, nunca intervenção principal
- acao_psicologica_inventario: máximo 120 caracteres
- Inclua somente tópicos com dados (score ou avaliação qualitativa disponível)
- JSON CRÍTICO: todas as strings em UMA ÚNICA LINHA — nunca use quebra de linha literal dentro de valores string

SCHEMA JSON:
{
  "padrao_sistemico": "string",
  "topicos": [
    {
      "topico_codigo": "T01",
      "leitura_tecnica": "string",
      "correlacoes": "string",
      "hipotese_dinamica": "string",
      "trilhas_ativadas": ["1"],
      "programas_sugeridos": ["nome"],
      "dispositivos_sinalizados": ["nome ou null"],
      "alertas": "string ou null",
      "indicadores_monitoramento": ["indicador"],
      "acao_psicologica_inventario": "string max 120 chars"
    }
  ],
  "hierarquia_intervencao": ["T01"],
  "alertas_criticos": "string ou null",
  "recursos_protetivos": "string",
  "conclusao_tecnica_aep": "string"
}`
        resultadoPsicologia = await callClaudeStreaming(systemPsico, contexto, writer)
      }

      // ── Agente de Gestão ────────────────────────────────────────────────────
      let resultadoGestao: unknown = null
      if (modo === 'gestao' || modo === 'ambos') {
        await writer.write(sseEvent({ type: 'status', message: 'Agente de Gestão processando...' }))
        const systemGestao = `Você é um especialista em gestão organizacional e gestão de pessoas. Traduz riscos psicossociais em ações estruturais concretas e impacto financeiro mensurável. Sua linguagem é de negócio — direta, baseada em dados, sem termos clínicos.

Produza o diagnóstico organizacional EXCLUSIVAMENTE em JSON válido, sem texto antes ou depois.

REGRAS OBRIGATÓRIAS:
- Linguagem de negócio — sem termos clínicos
- T09 Alto/Crítico: priorizar reorganização estrutural antes de qualquer programa
- acao_organizacional_inventario: máximo 120 caracteres
- Risco de processo trabalhista: custo médio R$15.000 a R$80.000 por processo
- Inclua somente tópicos com dados (score ou avaliação qualitativa disponível)
- JSON CRÍTICO: todas as strings em UMA ÚNICA LINHA — nunca use quebra de linha literal dentro de valores string

SCHEMA JSON:
{
  "topicos": [
    {
      "topico_codigo": "T01",
      "diagnostico_estrutural": "string",
      "acoes": [
        {
          "descricao": "string",
          "responsavel_tipo": "RH | Liderança | Gestão | Externo",
          "prazo_referencia": "imediato | 30d | 60d | 90d",
          "complexidade": "baixa | media | alta",
          "indicador_resultado": "string"
        }
      ],
      "interdependencias": "string ou null",
      "acao_organizacional_inventario": "string max 120 chars"
    }
  ],
  "impacto_financeiro": {
    "absenteismo_estimado": "string com memória de cálculo",
    "risco_turnover": "string com estimativa",
    "risco_afastamento_previdenciario": "string",
    "risco_autuacao_nr1": "string",
    "risco_processo_trabalhista": "string",
    "economia_estimada_intervencao": "string",
    "resumo_executivo": "string — 3-4 linhas para diretoria"
  }
}`
        const userGestao = resultadoPsicologia
          ? `${contexto}\n\nANÁLISE PSICOLÓGICA JÁ REALIZADA:\n${JSON.stringify(resultadoPsicologia, null, 2)}`
          : contexto
        resultadoGestao = await callClaudeStreaming(systemGestao, userGestao, writer)
      }

      // ── Persistir ───────────────────────────────────────────────────────────
      const gerado_em = new Date().toISOString()

      // 1. Desativar análises anteriores do mesmo setor (preserva histórico com ativa = false)
      const { error: eDesativa } = await sb.schema('drps').from('analises_agente')
        .update({ ativa: false })
        .eq('aplicacao_id', aplicacao_id)
        .eq('setor_id', setor_id)
        .eq('ativa', true)
      if (eDesativa) throw new Error('Erro ao desativar análises anteriores: ' + eDesativa.message)

      // 2. Inserir nova análise (outputs originais imutáveis — nunca sobrescritos)
      const insertData: Record<string, unknown> = {
        aplicacao_id,
        setor_id,
        ativa: true,
        versao_prompt: VERSAO_PROMPT,
        gerado_em,
        gerado_por,
        psicologo_validado: false,
        gestao_validado: false,
        status_validacao: 'pendente',
      }
      if (resultadoPsicologia !== null) insertData.psicologo_output_completo = resultadoPsicologia
      if (resultadoGestao !== null) insertData.gestao_output_completo = resultadoGestao

      const { error: eInsert } = await sb.schema('drps').from('analises_agente').insert(insertData)
      if (eInsert) throw new Error('Erro ao salvar análise: ' + eInsert.message)

      // Envia resultado final
      await writer.write(sseEvent({
        type: 'result',
        psicologia: resultadoPsicologia,
        gestao: resultadoGestao,
        setor_id,
        gerado_em,
      }))
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Erro interno'
      console.error('agente-psicossocial:', msg)
      await writer.write(sseEvent({ type: 'error', error: msg }))
    } finally {
      await writer.close()
    }
  }

  // Dispara o processamento sem await — a resposta streaming mantém a função viva
  process()

  return new Response(readable, {
    headers: {
      ...corsHeaders,
      'Content-Type': 'text/event-stream',
      'Cache-Control': 'no-cache',
      'X-Accel-Buffering': 'no',
    },
  })
})
