// SYNTHESIS Platform — Supabase client config
window.SYNTHESIS_CONFIG = {
  SUPABASE_URL:      'https://fmlsvuxvicqvqyeedoth.supabase.co',
  SUPABASE_ANON_KEY: 'sb_publishable_vDb43os6d-BXS5nMY_AwQg_LQSTvOjA'
};

// Helper: returns a configured Supabase client.
// Requires the @supabase/supabase-js UMD bundle to be loaded BEFORE this file.
window.initSupabase = function () {
  if (typeof supabase === 'undefined') {
    throw new Error('Supabase JS não carregado. Inclua o CDN antes de chamar initSupabase().');
  }
  return supabase.createClient(
    window.SYNTHESIS_CONFIG.SUPABASE_URL,
    window.SYNTHESIS_CONFIG.SUPABASE_ANON_KEY,
    {
      auth: {
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: true
      }
    }
  );
};

// Helper: redireciona para login se não autenticado, valida role admin se exigido.
// Retorna { sb, session, usuario } quando autorizado, ou null (e redireciona) quando não.
window.requireAuth = async function (opts = {}) {
  const sb = window.initSupabase();
  const { data: { session } } = await sb.auth.getSession();
  if (!session) {
    location.href = opts.loginUrl || '/index.html';
    return null;
  }
  let usuario = null;
  try {
    const { data, error } = await sb.schema('core').from('usuarios')
      .select('id, email, nome, role, ativo, crp')
      .eq('id', session.user.id)
      .maybeSingle();
    if (error) throw error;
    usuario = data;
  } catch (e) {
    console.warn('[auth] não foi possível ler core.usuarios — provavelmente schema não exposto.', e);
  }
  if (opts.adminOnly) {
    const ok = usuario && ['admin_synthesis','psicologo'].includes(usuario.role);
    if (!ok) {
      alert('Acesso restrito à equipe SYNTHESIS.');
      await sb.auth.signOut();
      location.href = opts.loginUrl || '/index.html';
      return null;
    }
  }
  return { sb, session, usuario };
};
