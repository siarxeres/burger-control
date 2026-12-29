// Confere no Supabase se o pedido veio de um usuário logado.
// Retorna { user } quando o login é válido, ou { status, error } para responder.
export async function exigirLogin(req) {
  const match = /^Bearer\s+(\S+)$/i.exec(req.headers?.authorization || '');
  if (!match) return { status: 401, error: 'Faça login para usar este recurso.' };

  const url = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_KEY;
  if (!url || !key) return { status: 500, error: 'Configuração de login ausente no servidor.' };

  try {
    const resp = await fetch(`${url}/auth/v1/user`, {
      headers: { apikey: key, Authorization: `Bearer ${match[1]}` },
      signal: AbortSignal.timeout(8000),
    });
    if (resp.status >= 500) return { status: 503, error: 'Não foi possível conferir seu login. Tente de novo.' };
    const user = resp.ok ? await resp.json() : null;
    if (!user?.id) return { status: 401, error: 'Sua sessão expirou. Entre de novo.' };
    return { user };
  } catch {
    return { status: 503, error: 'Não foi possível conferir seu login. Tente de novo.' };
  }
}
