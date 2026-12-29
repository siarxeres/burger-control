-- PROPOSTA, ainda NÃO aplicada no banco: depende do ok do dono.
-- Meus serviços (/novo): tempo, preço e materiais de cada serviço, para calcular quanto cobrar.
-- Cria uma tabela e três colunas; não altera dado existente.
-- Para desfazer: drop table public.servicos;
--   alter table public.ajustes_firma drop column horas_dia, drop column ganho_pct, drop column insumos;

create table public.servicos (
  id         bigint generated always as identity primary key,
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  nome       text not null check (char_length(btrim(nome)) between 1 and 30),
  minutos    smallint not null check (minutos between 1 and 1440),
  preco      numeric(10,2) check (preco > 0),
  -- [{nome, rende}]: quantos atendimentos a embalagem rende neste serviço
  itens      jsonb not null default '[]' check (jsonb_typeof(itens) = 'array' and pg_column_size(itens) < 8000),
  created_at timestamptz not null default now()
);
create index servicos_user_idx on public.servicos (user_id);

alter table public.servicos enable row level security;

-- Cada pessoa só vê e altera os próprios serviços
create policy servicos_select on public.servicos
  for select to authenticated using ((select auth.uid()) = user_id);
create policy servicos_insert on public.servicos
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy servicos_update on public.servicos
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy servicos_delete on public.servicos
  for delete to authenticated using ((select auth.uid()) = user_id);
create policy so_com_plano on public.servicos
  as restrictive for insert to authenticated with check ((select public.pode_lancar()));

revoke all on public.servicos from anon, authenticated;
grant select, insert, update, delete on public.servicos to authenticated;

alter table public.ajustes_firma
  add column horas_dia numeric(4,2) check (horas_dia > 0 and horas_dia <= 24),
  add column ganho_pct numeric(4,2) check (ganho_pct between 0 and 60),
  -- [{nome, preco}]: preço pago em cada material, o mesmo para todos os serviços
  add column insumos   jsonb not null default '[]' check (jsonb_typeof(insumos) = 'array' and pg_column_size(insumos) < 32000);
