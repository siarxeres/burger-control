-- Relatório do MEI (/novo, tela 9): CNPJ, data de abertura e quanto foi vendido com nota em cada mês.
-- Só acrescenta colunas vazias em ajustes_firma; o acesso continua restrito à própria linha.
-- notas_mes guarda {"AAAA-MM": valor}. O CNPJ aceita letras (formato novo, de 2026).
-- Para desfazer: alter table public.ajustes_firma drop column cnpj, drop column aberta_em, drop column notas_mes;

alter table public.ajustes_firma
  add column cnpj      text check (cnpj ~ '^[0-9A-Z]{12}[0-9]{2}$'),
  add column aberta_em date,
  add column notas_mes jsonb not null default '{}'::jsonb check (jsonb_typeof(notas_mes) = 'object');
