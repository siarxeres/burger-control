import crypto from 'crypto';
import { enviarEmailConfirmacaoPagamento } from './_lib/email.js';

const DIAS_DE_TOLERANCIA = 5; // tempo para o próximo pagamento cair sem cortar o acesso

// Até quando vale o pagamento: vencimento + 1 mês (ou 1 ano) + tolerância. 31/01 + 1 mês = 28/02
export function pagoAte(vencimento, ciclo) {
  const [a, m, d] = String(vencimento).split('-').map(Number);
  if (!a || !m || !d) return null;
  const mes = ciclo === 'YEARLY' ? m - 1 + 12 : m;
  const ultimo = new Date(Date.UTC(a, mes + 1, 0)).getUTCDate();
  return new Date(Date.UTC(a, mes, Math.min(d, ultimo) + DIAS_DE_TOLERANCIA)).toISOString().slice(0, 10);
}

export default async function handler(req, res) {
  if (req.method !== 'POST')
    return res.status(405).json({ error: 'Método não permitido' });

  // Verifica se a chamada veio mesmo do Asaas (confere o token do header)
  const tokenRecebido = req.headers['asaas-access-token'] || '';
  const tokenEsperado = process.env.ASAAS_WEBHOOK_TOKEN || '';
  const aBuf = Buffer.from(tokenRecebido);
  const bBuf = Buffer.from(tokenEsperado);
  if (
    !tokenEsperado ||
    aBuf.length !== bBuf.length ||
    !crypto.timingSafeEqual(aBuf, bBuf)
  ) {
    return res.status(401).json({ error: 'Não autorizado' });
  }

  const supabaseUrl = process.env.SUPABASE_URL;
  const serviceKey  = process.env.SUPABASE_SERVICE_KEY;
  const asaasKey    = process.env.ASAAS_API_KEY;

  if (!supabaseUrl || !serviceKey)
    return res.status(500).json({ error: 'Variáveis de ambiente ausentes.' });

  const payload = req.body;
  const event   = payload?.event;

  // Só processa pagamentos confirmados
  if (!['PAYMENT_CONFIRMED', 'PAYMENT_RECEIVED'].includes(event))
    return res.status(200).json({ ignored: true });

  const subscriptionId = payload?.payment?.subscription;
  if (!subscriptionId)
    return res.status(200).json({ ignored: true, reason: 'pagamento avulso' });

  try {
    // 1. Busca assinatura no Asaas para ler externalReference (planoId|email|id do usuário)
    const subResp = await fetch(
      `https://www.asaas.com/api/v3/subscriptions/${subscriptionId}`,
      { headers: { 'access_token': asaasKey } }
    );
    const sub = await subResp.json();
    if (!subResp.ok) return res.status(502).json({ error: 'Asaas não respondeu a assinatura.' }); // o Asaas tenta de novo
    const extRef = sub.externalReference || '';
    const [planoId, email, userId] = extRef.split('|');

    if (!planoId || !email)
      return res.status(200).json({ ignored: true, reason: 'externalReference inválido' });

    // 2. Localiza o perfil: pelo id; nas assinaturas antigas, por asaas_customer_id e depois email
    const asaasCustomerId = payload?.payment?.customer || null;
    let profileFilter = `email=eq.${encodeURIComponent(email)}`;
    if (/^[0-9a-f-]{36}$/i.test(userId || '')) {
      profileFilter = `id=eq.${userId}`;
    } else if (asaasCustomerId) {
      const chkResp = await fetch(
        `${supabaseUrl}/rest/v1/profiles?asaas_customer_id=eq.${encodeURIComponent(asaasCustomerId)}&select=id&limit=1`,
        { headers: { 'apikey': serviceKey, 'Authorization': `Bearer ${serviceKey}` } }
      );
      const chkData = await chkResp.json();
      if (Array.isArray(chkData) && chkData.length > 0)
        profileFilter = `asaas_customer_id=eq.${encodeURIComponent(asaasCustomerId)}`;
    }

    // Pagamento antigo confirmado depois não pode encurtar o prazo já pago
    const ate = pagoAte(payload.payment.dueDate, sub.cycle);
    const atualResp = await fetch(
      `${supabaseUrl}/rest/v1/profiles?${profileFilter}&select=pago_ate`,
      { headers: { 'apikey': serviceKey, 'Authorization': `Bearer ${serviceKey}` } }
    );
    if (!atualResp.ok) return res.status(500).json({ error: 'Falha ao ler o perfil.' });
    const pagoAntes = (await atualResp.json())[0]?.pago_ate || '';

    const updateResp = await fetch(
      `${supabaseUrl}/rest/v1/profiles?${profileFilter}`,
      {
        method: 'PATCH',
        headers: {
          'Content-Type': 'application/json',
          'apikey': serviceKey,
          'Authorization': `Bearer ${serviceKey}`,
          'Prefer': 'return=minimal'
        },
        body: JSON.stringify({ plano: planoId, ...(ate && ate > pagoAntes && { pago_ate: ate }) })
      }
    );

    if (!updateResp.ok) {
      const err = await updateResp.text();
      return res.status(500).json({ error: 'Falha ao atualizar plano: ' + err });
    }

    try {
      await enviarEmailConfirmacaoPagamento(email, planoId);
    } catch (emailErr) {
      console.error('[webhook] Erro inesperado ao enviar email:', emailErr?.message || emailErr);
    }

    return res.status(200).json({ ok: true, plano: planoId, email });
  } catch (err) {
    return res.status(500).json({ error: 'Erro interno: ' + err.message });
  }
}
