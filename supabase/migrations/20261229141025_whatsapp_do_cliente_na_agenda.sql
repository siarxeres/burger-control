-- WhatsApp do cliente na agenda, opcional. Só acrescenta uma coluna vazia; as regras de acesso da tabela
-- continuam valendo (cada pessoa só vê os próprios horários).
-- Para desfazer: alter table public.agendamentos drop column whatsapp;
alter table public.agendamentos
  add column whatsapp text check (whatsapp ~ '^[0-9]{10,11}$');
