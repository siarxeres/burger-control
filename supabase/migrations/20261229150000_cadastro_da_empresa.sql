-- NÃO APLICADA: espera o ok do dono. Aplicar antes de publicar o código, senão a agenda e "Minha empresa" não gravam.
-- WhatsApp do cliente na agenda e cadastro "Minha empresa". Só acrescenta colunas vazias; as regras de acesso
-- das duas tabelas continuam valendo (cada pessoa só vê o que é seu, inclusive para administradores).
-- Os dados da empresa ficam em ajustes_firma, e não em profiles, porque os administradores leem profiles inteira.
-- avisos_em e consultoria_em: quando a pessoa aceitou; vazio = não aceitou ou retirou.
-- autorizacoes guarda a data de cada aceite e de cada retirada, escrita só pelo banco.
-- Para desfazer: drop function public.cadastros_para_consultoria(); drop trigger registra_autorizacoes on public.ajustes_firma; drop function public.registrar_autorizacoes();
--   drop table public.autorizacoes; alter table public.agendamentos drop column whatsapp;
--   alter table public.ajustes_firma drop column nome_negocio, drop column profissao, drop column cidade, drop column uf,
--   drop column whatsapp, drop column avisos_em, drop column consultoria_em;

alter table public.agendamentos
  add column whatsapp text check (whatsapp ~ '^[0-9]{10,11}$');

alter table public.ajustes_firma
  add column nome_negocio   text check (char_length(nome_negocio) between 1 and 60),
  add column profissao      text check (char_length(profissao) between 1 and 40),
  add column cidade         text check (char_length(cidade) between 1 and 60),
  add column uf             text check (uf ~ '^[A-Z]{2}$'),
  add column whatsapp       text check (whatsapp ~ '^[0-9]{10,11}$'),
  add column avisos_em      timestamptz,
  add column consultoria_em timestamptz;

create table public.autorizacoes (
  id      bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  tipo    text not null check (tipo in ('mensagens', 'consultoria')),
  aceitou boolean not null,
  em      timestamptz not null default now()
);
create index autorizacoes_user_idx on public.autorizacoes (user_id, em);

alter table public.autorizacoes enable row level security;
create policy autorizacoes_select on public.autorizacoes
  for select to authenticated using ((select auth.uid()) = user_id);
revoke all on public.autorizacoes from anon, authenticated;
grant select on public.autorizacoes to authenticated;

-- Roda como dono da tabela porque a pessoa não pode escrever no histórico
create function public.registrar_autorizacoes() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  antes_avisos boolean := false;
  antes_consultoria boolean := false;
begin
  if tg_op = 'UPDATE' then
    antes_avisos := old.avisos_em is not null;
    antes_consultoria := old.consultoria_em is not null;
  end if;
  if (new.avisos_em is not null) <> antes_avisos then
    insert into public.autorizacoes (user_id, tipo, aceitou, em)
    values (new.user_id, 'mensagens', new.avisos_em is not null, coalesce(new.avisos_em, now()));
  end if;
  if (new.consultoria_em is not null) <> antes_consultoria then
    insert into public.autorizacoes (user_id, tipo, aceitou, em)
    values (new.user_id, 'consultoria', new.consultoria_em is not null, coalesce(new.consultoria_em, now()));
  end if;
  return new;
end $$;
revoke all on function public.registrar_autorizacoes() from public, anon, authenticated;

create trigger registra_autorizacoes after insert or update on public.ajustes_firma
  for each row execute function public.registrar_autorizacoes();

-- Lista do painel administrativo: só quem aceitou a consultoria, e só o cadastro (decisão do dono, 29/12/2026).
-- Vendas, gastos, lucro, notas e clientes não saem daqui. Quem retira o aceite some na hora
create function public.cadastros_para_consultoria()
returns table (nome text, email text, nome_negocio text, profissao text, cidade text, uf text, whatsapp text, cnpj text, aceita_mensagens boolean, consultoria_em timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce(public.get_my_role(), '') not in ('admin', 'administrador') then
    raise exception 'Só para administradores' using errcode = '42501';
  end if;
  return query
    select p.full_name, p.email, a.nome_negocio, a.profissao, a.cidade, a.uf, a.whatsapp, a.cnpj, a.avisos_em is not null, a.consultoria_em
    from public.ajustes_firma a join public.profiles p on p.id = a.user_id
    where a.consultoria_em is not null
    order by a.consultoria_em desc;
end $$;
revoke all on function public.cadastros_para_consultoria() from public, anon;
grant execute on function public.cadastros_para_consultoria() to authenticated;
