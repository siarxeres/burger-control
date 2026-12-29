// Acesso do servidor ao banco (Supabase), com a chave que ignora as regras de acesso.
// Nunca usar com dados vindos do navegador sem conferir antes.
export async function banco(caminho, { metodo = 'GET', corpo, prefer } = {}) {
  const url = process.env.SUPABASE_URL, chave = process.env.SUPABASE_SERVICE_KEY;
  if (!url || !chave) throw new Error('Configuração do banco ausente no servidor.');
  const resp = await fetch(`${url}/rest/v1/${caminho}`, {
    method: metodo,
    headers: { 'Content-Type': 'application/json', apikey: chave, Authorization: `Bearer ${chave}`, ...(prefer && { Prefer: prefer }) },
    body: corpo === undefined ? undefined : JSON.stringify(corpo),
    signal: AbortSignal.timeout(8000),
  });
  const texto = await resp.text();
  if (!resp.ok) throw new Error(`Banco ${resp.status}: ${texto.slice(0, 200)}`);
  return texto ? JSON.parse(texto) : null;
}
