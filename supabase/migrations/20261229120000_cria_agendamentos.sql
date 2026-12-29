-- Agenda das telas novas (/novo): horários marcados com clientes.
-- Só cria uma tabela nova; não altera nenhuma tabela existente.
-- Para desfazer: drop table public.agendamentos;

create table public.agendamentos (
  id         bigint generated always as identity primary key,
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  cliente    text not null check (char_length(btrim(cliente)) between 1 and 40),
  servico    text check (char_length(servico) <= 30),
  valor      numeric(10,2) check (valor >= 0),
  data       date not null,
  hora       time not null,
  created_at timestamptz not null default now()
);

create index agendamentos_user_data_idx on public.agendamentos (user_id, data);

alter table public.agendamentos enable row level security;

-- Cada pessoa só vê e altera os próprios horários
create policy agendamentos_select on public.agendamentos
  for select to authenticated using ((select auth.uid()) = user_id);
create policy agendamentos_insert on public.agendamentos
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy agendamentos_update on public.agendamentos
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy agendamentos_delete on public.agendamentos
  for delete to authenticated using ((select auth.uid()) = user_id);

revoke all on public.agendamentos from anon, authenticated;
grant select, insert, update, delete on public.agendamentos to authenticated;
