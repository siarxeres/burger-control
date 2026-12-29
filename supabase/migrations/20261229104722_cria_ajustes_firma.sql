-- Ajustes das telas novas (/novo): salário por dia, custos fixos, reserva, DAS e taxa do cartão.
-- Só cria uma tabela nova; não altera nenhuma tabela existente.
-- Para desfazer: drop table public.ajustes_firma;

create table public.ajustes_firma (
  user_id         uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  salario_dia     numeric(10,2) check (salario_dia >= 0),
  dias_mes        smallint not null default 22 check (dias_mes between 1 and 31),
  custos_fixos    numeric(10,2) check (custos_fixos >= 0),
  das_valor       numeric(10,2) check (das_valor >= 0),
  das_pago_em     text check (das_pago_em ~ '^\d{4}-\d{2}$'),
  reserva_meta    numeric(10,2) check (reserva_meta >= 0),
  reserva_inicial numeric(10,2) not null default 0 check (reserva_inicial >= 0),
  reserva_desde   date not null default (date_trunc('month', now() at time zone 'America/Sao_Paulo')::date),
  taxa_cartao     numeric(5,2) not null default 0 check (taxa_cartao between 0 and 100)
);

alter table public.ajustes_firma enable row level security;

-- Cada pessoa só vê e altera os próprios ajustes
create policy ajustes_firma_select on public.ajustes_firma
  for select to authenticated using ((select auth.uid()) = user_id);
create policy ajustes_firma_insert on public.ajustes_firma
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy ajustes_firma_update on public.ajustes_firma
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

revoke all on public.ajustes_firma from anon, authenticated;
grant select, insert, update on public.ajustes_firma to authenticated;
