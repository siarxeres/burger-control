import { createHash } from 'node:crypto';
import { banco } from './_lib/banco.js';
import { enviarEmailDeAcesso } from './_lib/email.js';

// Criar conta e recuperar senha das telas novas. O Supabase cria a conta e o link; quem manda o e-mail
// é o Resend, porque o envio que vem com o Supabase é só para testes e para depois de poucos e-mails por hora.
const APP = 'https://minhafirma.app/novo';
const TERMOS = '2026-12-29'; // versão dos textos de /termos e /privacidade; a mesma de novo.html

export default async function handler(req, res) {
  if (req.method !== 'POST') return res.status(405).json({ codigo: 'metodo' });

  const { acao, nome, senha, aceite } = req.body || {};
  const email = String(req.body?.email || '').trim().toLowerCase();
  if (!['criar', 'recuperar'].includes(acao)) return res.status(400).json({ codigo: 'pedido' });
  if (email.length > 254 || !/^[^\s@<>"]+@[^\s@<>"]+\.[^\s@<>"]+$/.test(email)) return res.status(400).json({ codigo: 'email_address_invalid' });
  if (acao === 'criar' && (typeof senha !== 'string' || senha.length < 6 || senha.length > 72)) return res.status(400).json({ codigo: 'weak_password' });

  const url = process.env.SUPABASE_URL, chave = process.env.SUPABASE_SERVICE_KEY;
  if (!url || !chave || !process.env.RESEND_API_KEY) return res.status(500).json({ codigo: 'configuracao' });

  try {
    const codigo = t => createHash('sha256').update(chave + t).digest('hex');
    const origem = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim();
    const pode = await banco('rpc/reservar_envio', { metodo: 'POST', corpo: { p_email: codigo(email), p_origem: codigo(origem) } });
    if (!pode) return res.status(429).json({ codigo: 'rate_limit' });

    const nomeLimpo = String(nome || '').trim().slice(0, 80);
    const resp = await fetch(`${url}/auth/v1/admin/generate_link`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', apikey: chave, Authorization: `Bearer ${chave}` },
      body: JSON.stringify(acao === 'criar'
        ? { type: 'signup', email, password: senha, ...(nomeLimpo && { data: { full_name: nomeLimpo } }) }
        : { type: 'recovery', email }),
      signal: AbortSignal.timeout(8000),
    });
    const dados = await resp.json().catch(() => ({}));
    if (!resp.ok) {
      const erro = dados.error_code || dados.code || '';
      // Na recuperação, não conta se o e-mail tem conta ou não
      if (acao === 'recuperar' && resp.status === 404) return res.status(200).json({ ok: true });
      if (['email_exists', 'user_already_exists'].includes(erro)) return res.status(409).json({ codigo: 'user_already_exists' });
      if (['weak_password', 'email_address_invalid', 'validation_failed'].includes(erro)) return res.status(400).json({ codigo: erro });
      throw new Error(`Login ${resp.status} ${erro}`);
    }
    if (!dados.hashed_token) throw new Error('Link sem código');

    // Guarda o aceite marcado no cadastro. Se falhar, o app pede de novo no primeiro acesso
    if (acao === 'criar' && aceite === TERMOS && dados.id)
      await banco('aceites?on_conflict=user_id,versao', { metodo: 'POST', corpo: { user_id: dados.id, versao: TERMOS }, prefer: 'resolution=ignore-duplicates,return=minimal' })
        .catch(err => console.error('[conta] Aceite não gravado:', err?.message || err));

    // Depois do # o endereço não vai para nenhum servidor nem fica em registros
    const link = `${APP}#${new URLSearchParams({ token_hash: dados.hashed_token, type: acao === 'criar' ? 'signup' : 'recovery' })}`;
    await enviarEmailDeAcesso(email, acao, link);
    return res.status(200).json({ ok: true });
  } catch (err) {
    console.error('[conta]', err?.message || err);
    return res.status(502).json({ codigo: 'falha' });
  }
}
