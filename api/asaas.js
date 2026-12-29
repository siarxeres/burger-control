import { exigirLogin } from './_lib/auth.js';
import { banco } from './_lib/banco.js';

const BASE = 'https://www.asaas.com/api/v3';

// Cria a assinatura de quem está logado. O preço vem sempre da tabela de planos, nunca do navegador.
export default async function handler(req, res) {
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'Método não permitido' });
  }

  const login = await exigirLogin(req);
  if (!login.user) return res.status(login.status).json({ error: login.error });

  const apiKey = process.env.ASAAS_API_KEY;
  if (!apiKey) return res.status(500).json({ error: 'Chave Asaas não configurada.' });

  const { cpfcnpj, planoId, ciclo, metodo } = req.body || {};
  const { id: userId, email } = login.user;

  const cleanDoc = String(cpfcnpj || '').replace(/\D/g, '');
  if (cleanDoc.length !== 11 && cleanDoc.length !== 14)
    return res.status(400).json({ error: 'CPF (11 dígitos) ou CNPJ (14 dígitos) inválido.' });

  const billingType = { pix: 'PIX', boleto: 'BOLETO', cartao: 'CREDIT_CARD' }[metodo] || 'PIX';
  const cycle = ciclo === 'YEARLY' ? 'YEARLY' : 'MONTHLY';

  const asaas = async (caminho, metodoHttp = 'GET', corpo) => {
    const resp = await fetch(BASE + caminho, {
      method: metodoHttp,
      headers: { 'Content-Type': 'application/json', access_token: apiKey },
      body: corpo && JSON.stringify(corpo),
      signal: AbortSignal.timeout(15000),
    });
    const data = await resp.json().catch(() => ({}));
    if (!resp.ok) throw new Error(data.errors?.[0]?.description || `Asaas respondeu ${resp.status}`);
    return data;
  };

  try {
    const [plano] = await banco(`planos?id=eq.${encodeURIComponent(String(planoId || ''))}&ativo=is.true&select=*`);
    const value = !plano ? 0 : cycle === 'YEARLY' ? Number(plano.valor_ano) || Math.round(plano.preco_anual * 1200) / 100 : Number(plano.preco_mensal);
    if (!(value > 0)) return res.status(400).json({ error: 'Plano inválido.' });

    const [perfil] = await banco(`profiles?id=eq.${userId}&select=full_name,plano,pago_ate,asaas_customer_id`);
    if (!perfil) return res.status(409).json({ error: 'Entre no app uma vez antes de assinar.' });

    // 1. Usa o cadastro que a pessoa já tem no Asaas ou cria um
    let customerId = perfil.asaas_customer_id;
    if (!customerId) customerId = (await asaas(`/customers?email=${encodeURIComponent(email)}&limit=1`)).data?.[0]?.id;
    if (!customerId) customerId = (await asaas('/customers', 'POST', { name: perfil.full_name || email, email, cpfCnpj: cleanDoc })).id;
    if (customerId !== perfil.asaas_customer_id)
      await banco(`profiles?id=eq.${userId}`, { metodo: 'PATCH', corpo: { asaas_customer_id: customerId }, prefer: 'return=minimal' });

    // 2. Não cria duas assinaturas: quem já tem uma recebe o link da cobrança em aberto
    const ativas = (await asaas(`/subscriptions?customer=${customerId}&status=ACTIVE&limit=100`)).data || [];
    for (const sub of ativas.filter(s => String(s.externalReference || '').split('|')[0] === plano.id)) {
      const pagamentos = (await asaas(`/payments?subscription=${sub.id}&limit=100`)).data || [];
      const jaPagou = pagamentos.some(p => ['RECEIVED', 'CONFIRMED', 'RECEIVED_IN_CASH'].includes(p.status));
      const mesma = sub.cycle === cycle && Number(sub.value) === value;
      if (!jaPagou && !mesma) { await asaas(`/subscriptions/${sub.id}`, 'DELETE'); continue; } // nunca paga: troca pela nova escolha
      const aberta = pagamentos.filter(p => ['PENDING', 'OVERDUE'].includes(p.status)).sort((a, b) => a.dueDate.localeCompare(b.dueDate))[0];
      if (aberta?.invoiceUrl) return res.status(200).json({ paymentLink: aberta.invoiceUrl, subscriptionId: sub.id });
      return res.status(409).json({ error: 'Sua assinatura já está ativa.' });
    }

    // 3. Cria a assinatura
    const amanha = new Date();
    amanha.setDate(amanha.getDate() + 1);
    const sub = await asaas('/subscriptions', 'POST', {
      customer: customerId,
      billingType,
      value,
      nextDueDate: amanha.toISOString().split('T')[0],
      cycle,
      description: plano.id === 'mei' ? 'Minha Firma' : `Plano ${plano.nome} - Minha Firma`,
      externalReference: `${plano.id}|${email}|${userId}`,
      callback: { successUrl: `https://minhafirma.app/obrigado${plano.id === 'mei' ? '?de=novo' : ''}`, autoRedirect: true },
    });

    // 4. O link fica no primeiro pagamento, que o Asaas gera sozinho
    const pmt = (await asaas(`/payments?subscription=${sub.id}&limit=1`)).data?.[0];
    return res.status(200).json({ paymentLink: pmt?.invoiceUrl || pmt?.bankSlipUrl || null, subscriptionId: sub.id });
  } catch (err) {
    console.error('[asaas]', err?.message || err);
    return res.status(500).json({ error: 'Não foi possível gerar a cobrança. Tente de novo.' });
  }
}
