// =============================================================================
//  SYNTHESIS Platform — Design System
//
//  Constantes de marca, geração padronizada de PDFs e templates de documentos.
//
//  Uso típico:
//    <script src="../shared/design-system.js"></script>
//    <script>
//      SynthesisDS.generatePDF({
//        template: 'relatorio_drps',
//        titulo:   'Relatório DRPS — 2026/1',
//        empresa:  { razao_social: 'ACME LTDA', cnpj_formatado: '00.000.000/0001-00' },
//        dados:    { ... },                              // específico do template
//        arquivo:  'Relatorio_DRPS_ACME_2026.pdf',
//        destino:  'download'                            // 'download' | 'blob' | 'storage'
//      });
//    </script>
//
//  Pré-requisitos:
//    - Logos em /assets/logo_azul.png e /assets/logo_colorida.png
//    - Para destino 'storage': bucket 'documentos' criado no Supabase Storage,
//      e cliente Supabase autenticado disponível em window.SynthesisDS._sb
//      (ou passado via opts.sb).
// =============================================================================

(function () {
  'use strict';

  // ───────── CONSTANTES DE MARCA ─────────
  const BRAND = {
    NAME:    'SYNTHESIS',
    TAGLINE: 'Psicologia e Consultoria Organizacional'
  };

  const COLORS = {
    AZUL:        '#1A2E5A',
    AZUL_MID:    '#2C4F7C',
    AZUL_LIGHT:  '#EAF0F8',
    DOURADO:     '#C8A96E',
    DOURADO_LT:  '#E8D6A8',
    CREME:       '#F7F3EC',
    BRANCO:      '#FFFFFF',
    CINZA:       '#F4F6F8',
    CINZA_BRD:   '#E2E8F0',
    TEXTO:       '#1A2733',
    TEXTO_MID:   '#4A5568',
    TEXTO_LT:    '#8A99A8',
    SENS:        '#C0392B',
    WARN:        '#E67E22',
    LEVE:        '#2980B9'
  };

  const FONTS = {
    SANS:  "'DM Sans', system-ui, -apple-system, sans-serif",
    SERIF: "'DM Serif Display', Georgia, serif"
  };

  // Caminhos relativos à raiz do site (servir frontend a partir da raiz).
  const ASSETS = {
    LOGO_AZUL:     '/assets/logo_azul.png',     // claro sobre azul (header escuro)
    LOGO_COLORIDA: '/assets/logo_colorida.png', // dourado sobre transparente
    LOGO_MONO:     '/assets/logo_mono.png'      // azul sobre branco
  };

  const SIGNATURE = {
    NOME: 'Dra. Cláudia Scheneider',
    CRP:  'CRP 06/228061',
    ROLE: 'Responsável Técnica · Psicologia Organizacional'
  };

  // ───────── CDNs (com fallback) ─────────
  const HTML2PDF_URLS = [
    'https://cdnjs.cloudflare.com/ajax/libs/html2pdf.js/0.10.1/html2pdf.bundle.min.js',
    'https://cdn.jsdelivr.net/npm/html2pdf.js@0.10.1/dist/html2pdf.bundle.min.js'
  ];

  // ───────── HELPERS ─────────
  function escapeHtml(s) {
    return String(s == null ? '' : s)
      .replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;')
      .replace(/"/g,'&quot;').replace(/'/g,'&#39;');
  }

  function formatDate(d) {
    if (!d) return '—';
    const dt = (d instanceof Date) ? d : new Date(d);
    if (isNaN(dt.getTime())) return '—';
    return dt.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit', year: 'numeric' });
  }

  function formatDateLong(d) {
    if (!d) return '—';
    const dt = (d instanceof Date) ? d : new Date(d);
    if (isNaN(dt.getTime())) return '—';
    const meses = ['janeiro','fevereiro','março','abril','maio','junho',
                   'julho','agosto','setembro','outubro','novembro','dezembro'];
    return `${dt.getDate()} de ${meses[dt.getMonth()]} de ${dt.getFullYear()}`;
  }

  function slugify(s) {
    return String(s || '').normalize('NFD').replace(/[̀-ͯ]/g,'')
      .toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-+|-+$/g,'').slice(0,80);
  }

  function loadHtml2Pdf() {
    if (typeof html2pdf !== 'undefined') return Promise.resolve();
    return new Promise((resolve, reject) => {
      let i = 0;
      const tentar = () => {
        if (i >= HTML2PDF_URLS.length) return reject(new Error('html2pdf.js não carregou em nenhum CDN'));
        const s = document.createElement('script');
        s.src = HTML2PDF_URLS[i];
        s.async = false;
        s.onload  = () => (typeof html2pdf !== 'undefined') ? resolve() : (i++, tentar());
        s.onerror = () => { i++; tentar(); };
        document.head.appendChild(s);
      };
      tentar();
    });
  }

  // ───────── CSS BASE DO DOCUMENTO ─────────
  function buildBaseCSS() {
    return `
      @import url('https://fonts.googleapis.com/css2?family=DM+Sans:wght@400;500;600;700&family=DM+Serif+Display&display=swap');
      .syn-doc { color: ${COLORS.TEXTO}; font-family: ${FONTS.SANS}; line-height: 1.55; font-size: 11.5pt; }
      .syn-doc h1, .syn-doc h2, .syn-doc h3 { font-family: ${FONTS.SERIF}; color: ${COLORS.AZUL}; font-weight: normal; }
      .syn-doc h1 { font-size: 24pt; line-height: 1.15; margin: 0 0 8px; }
      .syn-doc h2 { font-size: 16pt; margin: 18px 0 8px; padding-bottom: 5px; border-bottom: 1.5px solid ${COLORS.DOURADO}; }
      .syn-doc h3 { font-size: 13pt; margin: 14px 0 6px; }
      .syn-doc p  { margin: 0 0 8px; }
      .syn-doc strong { color: ${COLORS.AZUL}; }
      .syn-doc table { width: 100%; border-collapse: collapse; font-size: 10.5pt; margin: 10px 0; }
      .syn-doc th, .syn-doc td { padding: 7px 9px; text-align: left; border: 1px solid ${COLORS.CINZA_BRD}; vertical-align: top; }
      .syn-doc th { background: ${COLORS.CREME}; color: ${COLORS.AZUL}; font-weight: 600; font-size: 10pt; text-transform: uppercase; letter-spacing: 0.04em; }
      .syn-doc tbody tr:nth-child(even) { background: ${COLORS.CINZA}; }

      /* === Capa === */
      .syn-capa {
        page-break-after: always;
        height: 100vh;
        display: flex;
        flex-direction: column;
        justify-content: space-between;
        text-align: center;
        padding: 40px 0;
      }
      .syn-capa-top { display: flex; flex-direction: column; align-items: center; gap: 10px; }
      .syn-capa-logo { height: 110px; }
      .syn-capa-tag {
        font-size: 11pt; letter-spacing: 0.18em; color: ${COLORS.DOURADO};
        text-transform: uppercase; font-weight: 600;
      }
      .syn-capa-titulo {
        font-family: ${FONTS.SERIF}; font-size: 32pt; color: ${COLORS.AZUL};
        margin-top: 60px; line-height: 1.2;
      }
      .syn-capa-empresa {
        font-size: 14pt; color: ${COLORS.TEXTO_MID}; margin-top: 18px;
        letter-spacing: 0.03em;
      }
      .syn-capa-empresa strong { color: ${COLORS.AZUL}; font-weight: 600; }
      .syn-capa-data {
        font-size: 11pt; color: ${COLORS.TEXTO_LT}; margin-top: 30px;
        font-style: italic;
      }
      .syn-capa-bottom {
        font-size: 9.5pt; color: ${COLORS.TEXTO_LT};
        border-top: 1px solid ${COLORS.DOURADO};
        padding-top: 12px; margin-top: 30px;
      }

      /* === Cabeçalho/rodapé das páginas internas === */
      .syn-pagina { padding: 8px 0 14px; }
      .syn-pagina-header {
        display: flex; justify-content: space-between; align-items: center;
        font-size: 9.5pt; color: ${COLORS.TEXTO_MID};
        border-bottom: 1px solid ${COLORS.DOURADO};
        padding-bottom: 6px; margin-bottom: 14px;
      }
      .syn-pagina-header img { height: 22px; }
      .syn-pagina-header .meta { color: ${COLORS.TEXTO_LT}; font-size: 9pt; }

      /* === Identificação no início do corpo === */
      .syn-identificacao {
        background: ${COLORS.CREME}; border-left: 3px solid ${COLORS.DOURADO};
        padding: 14px 18px; border-radius: 4px;
        font-size: 10.5pt; margin-bottom: 18px;
      }
      .syn-identificacao .row { display: grid; grid-template-columns: 140px 1fr; gap: 4px 12px; margin-bottom: 4px; }
      .syn-identificacao .lbl { color: ${COLORS.TEXTO_LT}; text-transform: uppercase; font-size: 9pt; font-weight: 600; letter-spacing: 0.05em; }

      /* === Pills/badges === */
      .syn-pill {
        display: inline-block; padding: 2px 9px; border-radius: 999px;
        font-size: 9pt; font-weight: 700; text-transform: uppercase; letter-spacing: 0.04em;
      }
      .syn-pill.alta    { background: rgba(192,57,43,0.10);  color: ${COLORS.SENS}; }
      .syn-pill.media   { background: rgba(230,126,34,0.12); color: ${COLORS.WARN}; }
      .syn-pill.baixa   { background: rgba(41,128,185,0.10); color: ${COLORS.LEVE}; }
      .syn-pill.critico { background: ${COLORS.SENS}; color: ${COLORS.BRANCO}; }

      /* === Assinatura === */
      .syn-assinatura {
        margin-top: 50px; padding-top: 18px;
        border-top: 1.5px solid ${COLORS.DOURADO};
        text-align: center; page-break-inside: avoid;
      }
      .syn-assinatura .nome {
        font-family: ${FONTS.SERIF}; font-size: 14pt; color: ${COLORS.AZUL};
        margin-bottom: 2px;
      }
      .syn-assinatura .role { font-size: 9.5pt; color: ${COLORS.TEXTO_MID}; }
      .syn-assinatura .crp  { font-size: 10pt; color: ${COLORS.DOURADO}; font-weight: 600; margin-top: 4px; }

      /* === Rodapé final === */
      .syn-foot {
        margin-top: 28px; padding-top: 10px;
        border-top: 1px solid ${COLORS.CINZA_BRD};
        font-size: 8.5pt; color: ${COLORS.TEXTO_LT}; text-align: center;
        font-style: italic;
      }

      /* Quebras de página */
      .syn-pagebreak { page-break-after: always; }
      .syn-avoid-break { page-break-inside: avoid; }
    `;
  }

  // ───────── BLOCOS REUTILIZÁVEIS ─────────

  function renderCapa(cfg) {
    const { titulo, subtitulo, empresa, data, logoUrl } = cfg;
    const logoSrc = logoUrl || ASSETS.LOGO_COLORIDA;
    const dataFmt = data ? formatDateLong(data) : formatDateLong(new Date());
    return `
      <div class="syn-capa">
        <div class="syn-capa-top">
          <img class="syn-capa-logo" src="${escapeHtml(logoSrc)}" alt="SYNTHESIS">
          <div class="syn-capa-tag">${escapeHtml(BRAND.TAGLINE)}</div>
        </div>
        <div>
          <div class="syn-capa-titulo">${escapeHtml(titulo)}</div>
          ${subtitulo ? `<div class="syn-capa-empresa">${escapeHtml(subtitulo)}</div>` : ''}
          ${empresa ? `<div class="syn-capa-empresa">Empresa: <strong>${escapeHtml(empresa.razao_social || empresa)}</strong>${empresa.cnpj_formatado ? ' · CNPJ ' + escapeHtml(empresa.cnpj_formatado) : ''}</div>` : ''}
          <div class="syn-capa-data">${escapeHtml(dataFmt)}</div>
        </div>
        <div class="syn-capa-bottom">
          ${escapeHtml(BRAND.NAME)} — ${escapeHtml(BRAND.TAGLINE)}<br>
          Documento de uso técnico · Responsável: ${escapeHtml(SIGNATURE.NOME)} · ${escapeHtml(SIGNATURE.CRP)}
        </div>
      </div>
    `;
  }

  function renderPaginaHeader(cfg) {
    const { titulo, empresa } = cfg;
    return `
      <div class="syn-pagina-header">
        <img src="${escapeHtml(ASSETS.LOGO_MONO)}" alt="SYNTHESIS">
        <div class="meta">${escapeHtml(titulo || '')}${empresa ? ' · ' + escapeHtml(empresa.razao_social || empresa) : ''}</div>
      </div>
    `;
  }

  function renderIdentificacao(cfg) {
    const { empresa, data, responsavel } = cfg;
    const linhas = [];
    if (empresa) {
      linhas.push(['Empresa', empresa.razao_social || empresa]);
      if (empresa.cnpj_formatado) linhas.push(['CNPJ', empresa.cnpj_formatado]);
      if (empresa.endereco) {
        const e = empresa.endereco;
        const end = [e.rua, e.numero, e.cidade, e.estado, e.cep].filter(Boolean).join(', ');
        if (end) linhas.push(['Endereço', end]);
      }
    }
    linhas.push(['Data do documento', formatDate(data || new Date())]);
    linhas.push(['Responsável técnico', (responsavel && responsavel.nome) || SIGNATURE.NOME]);
    if (responsavel && responsavel.crp) linhas.push(['CRP', responsavel.crp]);
    else linhas.push(['CRP', SIGNATURE.CRP]);
    return `
      <div class="syn-identificacao">
        ${linhas.map(([l,v]) => `
          <div class="row"><span class="lbl">${escapeHtml(l)}</span><span>${escapeHtml(v || '—')}</span></div>
        `).join('')}
      </div>
    `;
  }

  function renderAssinatura(cfg) {
    const r = (cfg && cfg.responsavel) || {};
    return `
      <div class="syn-assinatura">
        <div class="nome">${escapeHtml(r.nome || SIGNATURE.NOME)}</div>
        <div class="role">${escapeHtml(r.role || SIGNATURE.ROLE)}</div>
        <div class="crp">${escapeHtml(r.crp || SIGNATURE.CRP)}</div>
      </div>
    `;
  }

  function renderRodape() {
    return `
      <div class="syn-foot">
        ${escapeHtml(BRAND.NAME)} — ${escapeHtml(BRAND.TAGLINE)} · Documento gerado em ${escapeHtml(formatDateLong(new Date()))}<br>
        Este material é confidencial e destina-se exclusivamente à empresa identificada.
      </div>
    `;
  }

  // ───────── TEMPLATES DE DOCUMENTOS ─────────
  // Cada template recebe `dados` (livre conforme tipo) e devolve { titulo, body }.
  // O body é só o miolo — capa, header de página, assinatura e rodapé são adicionados pela generatePDF.

  const TEMPLATES = {
    relatorio_drps: {
      titulo_padrao: 'Relatório DRPS — Diagnóstico de Riscos Psicossociais',
      arquivo_padrao: (cfg) => `Relatorio_DRPS_${slugify(cfg.empresa && cfg.empresa.razao_social || 'empresa')}.pdf`,
      body(dados, cfg) {
        const d = dados || {};
        const respN = d.total_respostas != null ? d.total_respostas : '—';
        const setN  = d.total_setores != null ? d.total_setores : '—';
        const escoresHtml = (d.escores_topico || []).length ? `
          <h2>Resultados por Tópico</h2>
          <table>
            <thead><tr><th>Tópico</th><th>Gravidade média</th><th>Classificação</th></tr></thead>
            <tbody>
              ${d.escores_topico.map(e => `
                <tr>
                  <td>${escapeHtml(e.codigo || '')} — ${escapeHtml(e.nome || '')}</td>
                  <td>${e.gravidade != null ? e.gravidade.toFixed(2) : '—'}</td>
                  <td>${classificacaoPill(e.gravidade)}</td>
                </tr>
              `).join('')}
            </tbody>
          </table>` : '';
        const setoresHtml = (d.setores || []).length ? `
          <h2>Análise por Setor</h2>
          <table>
            <thead><tr><th>Setor</th><th>N respostas</th><th>Tópicos críticos</th></tr></thead>
            <tbody>
              ${d.setores.map(s => `
                <tr>
                  <td>${escapeHtml(s.nome)}</td>
                  <td>${s.n_respostas != null ? s.n_respostas : '—'}</td>
                  <td>${escapeHtml((s.topicos_criticos || []).join(', ') || '—')}</td>
                </tr>
              `).join('')}
            </tbody>
          </table>` : '';
        return `
          <h2>Resumo Executivo</h2>
          <p>Este relatório apresenta o resultado do <strong>Diagnóstico de Riscos Psicossociais (DRPS)</strong>
          conforme estabelecido na <strong>NR-1</strong>, conduzido pela equipe técnica da SYNTHESIS.</p>
          <p>Período de coleta: <strong>${escapeHtml(d.periodo || '—')}</strong>.
          Foram coletadas <strong>${escapeHtml(String(respN))}</strong> respostas em
          <strong>${escapeHtml(String(setN))}</strong> setores.</p>

          ${d.resumo_executivo ? `<p>${escapeHtml(d.resumo_executivo)}</p>` : ''}
          ${escoresHtml}
          ${setoresHtml}

          ${d.consideracoes ? `<h2>Considerações Técnicas</h2><p>${escapeHtml(d.consideracoes).replace(/\n/g,'<br>')}</p>` : ''}
        `;
      }
    },

    inventario_riscos: {
      titulo_padrao: 'Inventário de Riscos Psicossociais',
      arquivo_padrao: (cfg) => `Inventario_Riscos_${slugify(cfg.empresa && cfg.empresa.razao_social || 'empresa')}.pdf`,
      body(dados, cfg) {
        const itens = (dados && dados.itens) || [];
        if (!itens.length) return `<p style="font-style:italic;color:${COLORS.TEXTO_LT}">Sem itens cadastrados no inventário.</p>`;
        return `
          <h2>Inventário de Riscos</h2>
          <p>Cruzamento entre gravidade calculada (das respostas do DRPS) e probabilidade
          avaliada qualitativamente pela equipe técnica, conforme matriz NR-1.</p>
          <table>
            <thead>
              <tr>
                <th>Tópico / Fator</th>
                <th>Gravidade</th>
                <th>Probabilidade</th>
                <th>Risco Final</th>
                <th>Fontes Geradoras</th>
              </tr>
            </thead>
            <tbody>
              ${itens.map(i => `
                <tr>
                  <td><strong>${escapeHtml(i.topico || '')}</strong></td>
                  <td>${classificacaoPill(i.gravidade)}</td>
                  <td>${classificacaoPill(i.probabilidade)}</td>
                  <td>${riscoFinalPill(i.risco_final)}</td>
                  <td>${escapeHtml(i.fontes || '—')}</td>
                </tr>
              `).join('')}
            </tbody>
          </table>
        `;
      }
    },

    plano_acao: {
      titulo_padrao: 'Plano de Ação — Riscos Psicossociais',
      arquivo_padrao: (cfg) => `Plano_Acao_${slugify(cfg.empresa && cfg.empresa.razao_social || 'empresa')}.pdf`,
      body(dados, cfg) {
        const acoes = (dados && dados.acoes) || [];
        if (!acoes.length) return `<p style="font-style:italic;color:${COLORS.TEXTO_LT}">Sem ações cadastradas.</p>`;
        return `
          <h2>Ações Recomendadas</h2>
          <p>Plano de implementação alinhado às prioridades identificadas no inventário de riscos.</p>
          <table>
            <thead>
              <tr>
                <th>Ação</th>
                <th>Tópico</th>
                <th>Setor</th>
                <th>Responsável</th>
                <th>Prazo</th>
                <th>Prioridade</th>
                <th>Status</th>
              </tr>
            </thead>
            <tbody>
              ${acoes.map(a => `
                <tr>
                  <td><strong>${escapeHtml(a.titulo || '')}</strong>${a.descricao ? '<br><small>' + escapeHtml(a.descricao) + '</small>' : ''}</td>
                  <td>${escapeHtml(a.topico || '—')}</td>
                  <td>${escapeHtml(a.setor || '—')}</td>
                  <td>${escapeHtml(a.responsavel || '—')}</td>
                  <td>${a.prazo ? escapeHtml(formatDate(a.prazo)) : '—'}</td>
                  <td>${prioridadePill(a.prioridade)}</td>
                  <td>${escapeHtml(a.status || 'pendente')}</td>
                </tr>
              `).join('')}
            </tbody>
          </table>
        `;
      }
    },

    relatorio_canal: {
      titulo_padrao: 'Relatório do Canal de Escuta Protegida',
      arquivo_padrao: (cfg) => `Relatorio_Canal_${slugify(cfg.empresa && cfg.empresa.razao_social || 'empresa')}.pdf`,
      body(dados, cfg) {
        const d = dados || {};
        const totais = d.totais || {};
        const lista = d.manifestacoes || [];
        return `
          <h2>Resumo do Período</h2>
          <p>Período: <strong>${escapeHtml(d.periodo || '—')}</strong>.
          Foram registradas <strong>${escapeHtml(String(totais.total || 0))}</strong> manifestações no canal.</p>

          <table>
            <thead><tr><th>Nível</th><th>Total</th><th>Encerradas</th><th>Em análise</th><th>Novas</th></tr></thead>
            <tbody>
              <tr><td>Sensível</td><td>${totais.sensivel || 0}</td><td>${totais.sensivel_enc || 0}</td><td>${totais.sensivel_ana || 0}</td><td>${totais.sensivel_nov || 0}</td></tr>
              <tr><td>Moderado</td><td>${totais.moderado || 0}</td><td>${totais.moderado_enc || 0}</td><td>${totais.moderado_ana || 0}</td><td>${totais.moderado_nov || 0}</td></tr>
              <tr><td>Leve</td><td>${totais.leve || 0}</td><td>${totais.leve_enc || 0}</td><td>${totais.leve_ana || 0}</td><td>${totais.leve_nov || 0}</td></tr>
            </tbody>
          </table>

          ${lista.length ? `
            <h2>Manifestações</h2>
            <table>
              <thead><tr><th>Protocolo</th><th>Tipo</th><th>Nível</th><th>Status</th><th>Data</th></tr></thead>
              <tbody>
                ${lista.map(m => `
                  <tr>
                    <td>${escapeHtml(m.protocolo || '—')}</td>
                    <td>${escapeHtml(m.tipo || '—')}</td>
                    <td>${classificacaoPill(m.nivel)}</td>
                    <td>${escapeHtml(m.status || '—')}</td>
                    <td>${escapeHtml(formatDate(m.timestamp))}</td>
                  </tr>
                `).join('')}
              </tbody>
            </table>` : ''}

          ${d.consideracoes ? `<h2>Análise Técnica</h2><p>${escapeHtml(d.consideracoes).replace(/\n/g,'<br>')}</p>` : ''}
        `;
      }
    }
  };

  function classificacaoPill(v) {
    if (v == null || v === '—') return '—';
    if (typeof v === 'string') {
      const k = v.toLowerCase();
      if (k.includes('alta') || k === 'sensivel' || k === 'sensível') return `<span class="syn-pill alta">${escapeHtml(v)}</span>`;
      if (k.includes('média') || k.includes('media') || k === 'moderado') return `<span class="syn-pill media">${escapeHtml(v)}</span>`;
      if (k.includes('baixa') || k === 'leve') return `<span class="syn-pill baixa">${escapeHtml(v)}</span>`;
      return escapeHtml(v);
    }
    // numérico (1..5 ou similar)
    if (v >= 3.5) return `<span class="syn-pill alta">${v.toFixed(2)} · Alta</span>`;
    if (v >= 2.5) return `<span class="syn-pill media">${v.toFixed(2)} · Média</span>`;
    return `<span class="syn-pill baixa">${v.toFixed(2)} · Baixa</span>`;
  }

  function riscoFinalPill(v) {
    const k = String(v || '').toLowerCase();
    if (k === 'crítico' || k === 'critico') return `<span class="syn-pill critico">Crítico</span>`;
    return classificacaoPill(v);
  }

  function prioridadePill(v) {
    const map = { 1: 'alta', 2: 'media', 3: 'baixa' };
    if (typeof v === 'number') return `<span class="syn-pill ${map[v] || 'baixa'}">${['', 'Alta', 'Média', 'Baixa'][v] || '—'}</span>`;
    return classificacaoPill(v);
  }

  // ───────── GENERATE PDF ─────────

  async function generatePDF(config) {
    const cfg = Object.assign({
      template: null,
      titulo:   null,
      subtitulo: null,
      empresa:  null,
      data:     new Date(),
      dados:    null,
      conteudo: null,
      arquivo:  null,
      destino:  'download',  // 'download' | 'blob' | 'storage'
      storagePath: null,     // se destino === 'storage'
      sb:       null,        // cliente Supabase para storage (opcional)
      responsavel: null,     // { nome, crp, role } sobrescrevem assinatura
      logoUrl:  null         // sobrescreve logo da capa
    }, config || {});

    const tplDef = cfg.template ? TEMPLATES[cfg.template] : null;
    const titulo  = cfg.titulo  || (tplDef && tplDef.titulo_padrao) || 'Documento SYNTHESIS';
    const arquivo = cfg.arquivo || (tplDef && tplDef.arquivo_padrao(cfg)) || 'documento.pdf';

    // Body: prioriza conteudo cru, senão usa template, senão vazio
    let bodyHtml = '';
    if (cfg.conteudo) bodyHtml = cfg.conteudo;
    else if (tplDef)  bodyHtml = tplDef.body(cfg.dados, cfg);
    else bodyHtml = '<p style="font-style:italic">Nenhum conteúdo fornecido.</p>';

    const html = `
      <style>${buildBaseCSS()}</style>
      <div class="syn-doc">
        ${renderCapa({ titulo, subtitulo: cfg.subtitulo, empresa: cfg.empresa, data: cfg.data, logoUrl: cfg.logoUrl })}
        <div class="syn-pagina">
          ${renderPaginaHeader({ titulo, empresa: cfg.empresa })}
          <h1>${escapeHtml(titulo)}</h1>
          ${renderIdentificacao({ empresa: cfg.empresa, data: cfg.data, responsavel: cfg.responsavel })}
          ${bodyHtml}
          ${renderAssinatura({ responsavel: cfg.responsavel })}
          ${renderRodape()}
        </div>
      </div>
    `;

    // Renderiza fora da tela
    const wrap = document.createElement('div');
    wrap.style.cssText = 'position:fixed;left:-99999px;top:0;width:794px;'; // 210mm @ 96dpi
    wrap.innerHTML = html;
    document.body.appendChild(wrap);

    try {
      await loadHtml2Pdf();

      const opts = {
        margin: [12, 14, 16, 14], // mm: top, right, bottom, left
        filename: arquivo,
        image: { type: 'jpeg', quality: 0.95 },
        html2canvas: { scale: 2, useCORS: true, backgroundColor: '#FFFFFF' },
        jsPDF: { unit: 'mm', format: 'a4', orientation: 'portrait' },
        pagebreak: { mode: ['avoid-all','css','legacy'] }
      };

      const worker = window.html2pdf().set(opts).from(wrap.firstElementChild || wrap);

      if (cfg.destino === 'download') {
        await worker.save();
        return { ok: true, arquivo };
      }

      const blob = await worker.output('blob');

      if (cfg.destino === 'blob') {
        return { ok: true, arquivo, blob };
      }

      if (cfg.destino === 'storage') {
        const path = cfg.storagePath || autoStoragePath(cfg, arquivo);
        const upload = await saveToStorage(blob, path, { sb: cfg.sb, contentType: 'application/pdf', filename: arquivo });
        return { ok: true, arquivo, blob, storage: upload };
      }

      throw new Error('destino inválido: ' + cfg.destino);
    } finally {
      document.body.removeChild(wrap);
    }
  }

  function autoStoragePath(cfg, arquivo) {
    const empSlug = slugify((cfg.empresa && cfg.empresa.razao_social) || 'sem-empresa');
    const d = (cfg.data instanceof Date) ? cfg.data : new Date();
    const ano = d.getFullYear();
    const mes = String(d.getMonth() + 1).padStart(2, '0');
    return `${empSlug}/${ano}/${mes}/${arquivo}`;
  }

  // ───────── SUPABASE STORAGE ─────────
  // Bucket convencionado: 'documentos' (criar manualmente no Dashboard).
  // Estrutura: <empresa-slug>/<ano>/<mes>/<arquivo>.pdf

  async function saveToStorage(blob, path, opts) {
    opts = opts || {};
    const sb = opts.sb || (window.SynthesisDS && window.SynthesisDS._sb);
    if (!sb) throw new Error('Cliente Supabase não fornecido. Passe via opts.sb ou setSupabase(sb).');
    if (!blob)  throw new Error('Blob ausente.');
    if (!path)  throw new Error('Path no Storage ausente.');

    const bucket = opts.bucket || 'documentos';
    const { data, error } = await sb.storage.from(bucket).upload(path, blob, {
      contentType: opts.contentType || 'application/pdf',
      upsert:      opts.upsert !== false,
      cacheControl: '3600'
    });
    if (error) throw error;

    const { data: pub } = sb.storage.from(bucket).getPublicUrl(path);
    return {
      path: data.path,
      publicUrl: pub && pub.publicUrl,
      bucket
    };
  }

  function setSupabase(sb) {
    window.SynthesisDS._sb = sb;
  }

  // ───────── EXPORT ─────────
  window.SynthesisDS = {
    BRAND, COLORS, FONTS, ASSETS, SIGNATURE,
    TEMPLATES,
    generatePDF,
    saveToStorage,
    setSupabase,
    escapeHtml, formatDate, formatDateLong, slugify,
    _sb: null,
    version: '0.1.0'
  };
})();
