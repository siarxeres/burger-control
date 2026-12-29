-- PROPOSTA, ainda NÃO aplicada no banco: depende do ok do dono.
-- Meus insumos (/novo): lista de materiais com preço único e a ligação dos itens da nota com cada um.
-- Copia os preços que hoje estão em ajustes_firma.insumos; a coluna antiga fica como está, sem uso.
-- Para desfazer: drop table public.ligacoes_nota; drop table public.insumos;

create table public.insumos (
  id          bigint generated always as identity primary key,
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  nome        text not null check (char_length(btrim(nome)) between 1 and 40),
  preco       numeric(12,4) check (preco >= 0),
  preco_antes numeric(12,4) check (preco_antes >= 0),
  em          date,
  origem      text not null default 'mao' check (origem in ('mao', 'nota')),
  fornecedor  text check (char_length(fornecedor) <= 200),
  created_at  timestamptz not null default now()
);
create unique index insumos_user_nome_idx on public.insumos (user_id, lower(btrim(nome)));

create table public.ligacoes_nota (
  id        bigint generated always as identity primary key,
  user_id   uuid not null default auth.uid() references auth.users (id) on delete cascade,
  cnpj      text not null default '' check (char_length(cnpj) <= 14),
  item      text not null check (char_length(item) between 1 and 120),
  insumo_id bigint references public.insumos (id) on delete cascade, -- vazio: não é insumo
  emb       integer not null default 1 check (emb between 1 and 9999),
  unique (user_id, cnpj, item)
);
create index ligacoes_nota_insumo_idx on public.ligacoes_nota (insumo_id);

alter table public.insumos enable row level security;
alter table public.ligacoes_nota enable row level security;

-- Cada pessoa só vê e altera o que é seu; a ligação só aponta para insumo da própria pessoa
create policy insumos_select on public.insumos for select to authenticated using ((select auth.uid()) = user_id);
create policy insumos_insert on public.insumos for insert to authenticated with check ((select auth.uid()) = user_id);
create policy insumos_update on public.insumos for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy insumos_delete on public.insumos for delete to authenticated using ((select auth.uid()) = user_id);
create policy so_com_plano on public.insumos as restrictive for insert to authenticated with check ((select public.pode_lancar()));

create policy ligacoes_select on public.ligacoes_nota for select to authenticated using ((select auth.uid()) = user_id);
create policy ligacoes_insert on public.ligacoes_nota for insert to authenticated with check ((select auth.uid()) = user_id
  and (insumo_id is null or exists (select 1 from public.insumos i where i.id = insumo_id and i.user_id = (select auth.uid()))));
create policy ligacoes_update on public.ligacoes_nota for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id
  and (insumo_id is null or exists (select 1 from public.insumos i where i.id = insumo_id and i.user_id = (select auth.uid()))));
create policy ligacoes_delete on public.ligacoes_nota for delete to authenticated using ((select auth.uid()) = user_id);

revoke all on public.insumos, public.ligacoes_nota from anon, authenticated;
grant select, insert, update, delete on public.insumos, public.ligacoes_nota to authenticated;

insert into public.insumos (user_id, nome, preco, em)
select a.user_id, left(btrim(x ->> 'nome'), 40), (x ->> 'preco')::numeric, (now() at time zone 'America/Sao_Paulo')::date
from public.ajustes_firma a, jsonb_array_elements(a.insumos) x
where btrim(coalesce(x ->> 'nome', '')) <> ''
on conflict do nothing;
