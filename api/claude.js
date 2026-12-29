import { exigirLogin } from './_lib/auth.js';
import { banco } from './_lib/banco.js';

// Só o que o app usa: evita que alguém gaste com outro modelo ou com respostas enormes
const MODELOS = ['claude-sonnet-5-6'];
const MAX_TOKENS = 8000;

export default async function handler(req, res) {
  // Apenas POST é permitido
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'Método não permitido' });
  }

  // Só usuários logados podem gastar créditos de IA
  const login = await exigirLogin(req);
  if (!login.user) return res.status(login.status).json({ error: login.error });

  const apiKey = process.env.ANTHROPIC_API_KEY;
  if (!apiKey) {
    return res.status(500).json({ error: 'Chave de API não configurada.' });
  }

  const { model, max_tokens, messages, output_config } = req.body || {};
  if (!MODELOS.includes(model) || !(max_tokens > 0) || !Array.isArray(messages))
    return res.status(400).json({ error: 'Pedido inválido.' });

  // Conta a leitura antes de gastar; se a IA falhar, a leitura é devolvida
  let mes;
  try {
    mes = await banco('rpc/usar_ia', { metodo: 'POST', corpo: { p_user: login.user.id } });
  } catch (err) {
    console.error('[claude] Falha ao contar o uso:', err?.message || err);
    return res.status(503).json({ error: 'Não foi possível conferir seu plano. Tente de novo.' });
  }
  if (!mes) return res.status(429).json({ error: 'Você chegou ao limite de leituras do seu plano neste mês.', codigo: 'limite' });
  const devolver = () => banco('rpc/devolver_ia', { metodo: 'POST', corpo: { p_user: login.user.id, p_mes: mes } })
    .catch(err => console.error('[claude] Falha ao devolver a leitura:', err?.message || err));

  try {
    const response = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-api-key': apiKey,
        'anthropic-version': '2023-06-01',
      },
      body: JSON.stringify({ model, max_tokens: Math.min(max_tokens, MAX_TOKENS), messages, output_config }),
    });

    const data = await response.json();

    if (!response.ok) {
      await devolver();
      return res.status(response.status).json({ error: data.error?.message || 'Erro na API' });
    }

    return res.status(200).json(data);
  } catch (err) {
    await devolver();
    return res.status(500).json({ error: 'Erro interno: ' + err.message });
  }
}
