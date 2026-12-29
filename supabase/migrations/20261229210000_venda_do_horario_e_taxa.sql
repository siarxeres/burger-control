-- Horário da agenda que virou venda, e taxa do cartão "ainda não informada".
-- Aplicar ANTES do código. O app que está no ar continua funcionando com esta mudança.
-- Para desfazer: alter table public.agendamentos drop column venda_id;
--   update public.ajustes_firma set taxa_cartao = 0 where taxa_cartao is null;
--   alter table public.ajustes_firma alter column taxa_cartao set default 0, alter column taxa_cartao set not null;

-- Apagou a venda: o horário volta a aparecer como não anotado
alter table public.agendamentos add column venda_id bigint references public.receitas (id) on delete set null;
create index agendamentos_venda_id_idx on public.agendamentos (venda_id);

-- Vazio = não informada; zero = a pessoa disse que não paga taxa. Até aqui o zero era só o valor inicial
alter table public.ajustes_firma alter column taxa_cartao drop not null, alter column taxa_cartao drop default;
update public.ajustes_firma set taxa_cartao = null where taxa_cartao = 0;
