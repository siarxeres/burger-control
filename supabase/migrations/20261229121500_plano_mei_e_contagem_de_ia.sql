-- Plano único do Minha Firma para prestadores de serviço (decisão de 29/12/2026):
-- R$ 29 por mês ou R$ 290 por ano, 30 leituras de nota por mês, 14 dias grátis.
-- Também conta as leituras por IA de cada pessoa e guarda até quando o plano está pago.
-- Aplicar ANTES de publicar o código: /api/claude e /api/asaas dependem daqui.
-- Para desfazer: voltar protege_papel_e_plano() à versão de 20261229103250 e depois
--   drop function public.situacao_plano(), public.usar_ia(uuid), public.devolver_ia(uuid, date), public.fim_do_teste(timestamptz, int);
--   drop table public.uso_ia; alter table public.profiles drop column pago_ate;
--   delete from public.planos where id = 'mei'; alter table public.planos drop column valor_ano;

-- preco_anual guarda o valor por mês; valor_ano guarda o total cobrado no ano, quando a conta não é exata
alter table public.planos add column valor_ano numeric(10,2) check (valor_ano > 0);
alter table public.profiles add column pago_ate date;

insert into public.planos (id, nome, descricao, preco_mensal, preco_anual, valor_ano, max_lancamentos, max_cc, max_scans_ia,
  max_usuarios, max_relatorios_ia, tem_receitas, tem_dre, tem_export_csv, tem_dasn, ativo, ordem)
values ('mei', 'Minha Firma', 'Para prestadores de serviço e MEI.', 29, 24.17, 290, 999999, 10, 30, 1, 0, true, true, true, true, true, 5);

-- Uma linha por pessoa e mês. Só o servidor grava; cada pessoa pode ver a própria
create table public.uso_ia (
  user_id uuid not null references auth.users (id) on delete cascade,
  mes     date not null,
  usados  int  not null default 0 check (usados >= 0),
  primary key (user_id, mes)
);
alter table public.uso_ia enable row level security;
create policy uso_ia_select on public.uso_ia
  for select to authenticated using ((select auth.uid()) = user_id);
revoke all on public.uso_ia from anon, authenticated;
grant select on public.uso_ia to authenticated;

-- Fim do período grátis. Quem já tinha conta começa a contar na data de lançamento do plano
create function public.fim_do_teste(criada timestamptz, dias int)
returns timestamptz language sql immutable set search_path = '' as $$
  select greatest(criada, timestamptz '2026-12-29 00:00:00-03') + make_interval(days => dias);
$$;

-- Registra uma leitura e devolve o mês contado; devolve nulo quando a pessoa chegou ao limite
create function public.usar_ia(p_user uuid)
returns date language plpgsql security definer set search_path = '' as $$
declare
  p        public.profiles;
  v_limite int;
  v_hoje   date := (now() at time zone 'America/Sao_Paulo')::date;
  v_mes    date := date_trunc('month', now() at time zone 'America/Sao_Paulo')::date;
  v_ok     date;
begin
  select * into p from public.profiles where id = p_user;
  if not found then return null; end if;

  if p.role = 'admin' then
    v_limite := 2147483647;
  elsif coalesce(p.plano, 'gratis') = 'gratis' then
    -- O app atual (/) promete 30 dias; as telas novas, 14. Aqui vale o maior, sempre com 30 leituras
    if now() < greatest(p.created_at + interval '30 days', public.fim_do_teste(p.created_at, 14)) then v_limite := 30; else v_limite := 0; end if;
  elsif p.plano = 'mei' and (p.pago_ate is null or p.pago_ate < v_hoje) then
    v_limite := 0;
  else
    select coalesce(max_scans_ia, 0) + coalesce(max_relatorios_ia, 0) into v_limite from public.planos where id = p.plano;
  end if;
  if coalesce(v_limite, 0) <= 0 then return null; end if;

  insert into public.uso_ia as u (user_id, mes, usados) values (p_user, v_mes, 1)
  on conflict (user_id, mes) do update set usados = u.usados + 1 where u.usados < v_limite
  returning mes into v_ok;
  return v_ok;
end;
$$;

-- Desconta a leitura que falhou, para a pessoa não perder uma das 30
create function public.devolver_ia(p_user uuid, p_mes date)
returns void language sql security definer set search_path = '' as $$
  update public.uso_ia set usados = greatest(usados - 1, 0) where user_id = p_user and mes = p_mes;
$$;

-- Situação de quem está logado, para as telas novas.
-- estado: livre (administração e planos antigos), teste, teste_fim, pago ou vencido
create function public.situacao_plano()
returns json language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'estado', case
      when p.role = 'admin' or coalesce(p.plano, 'gratis') not in ('gratis', 'mei') then 'livre'
      when p.plano = 'mei' then case when p.pago_ate >= (now() at time zone 'America/Sao_Paulo')::date then 'pago' else 'vencido' end
      when now() < public.fim_do_teste(p.created_at, 14) then 'teste' else 'teste_fim' end,
    'dias', greatest(0, ceil(extract(epoch from public.fim_do_teste(p.created_at, 14) - now()) / 86400))::int,
    'pago_ate', p.pago_ate,
    'notas', coalesce((select u.usados from public.uso_ia u
      where u.user_id = p.id and u.mes = date_trunc('month', now() at time zone 'America/Sao_Paulo')::date), 0),
    'limite', case when p.role = 'admin' then null
      when coalesce(p.plano, 'gratis') in ('gratis', 'mei') then m.max_scans_ia
      else (select coalesce(x.max_scans_ia, 0) + coalesce(x.max_relatorios_ia, 0) from public.planos x where x.id = p.plano) end,
    'mensal', m.preco_mensal, 'anual', m.valor_ano)
  from public.profiles p, public.planos m where p.id = auth.uid() and m.id = 'mei';
$$;

revoke execute on function public.usar_ia(uuid), public.devolver_ia(uuid, date), public.fim_do_teste(timestamptz, int), public.situacao_plano() from public, anon, authenticated;
grant execute on function public.usar_ia(uuid), public.devolver_ia(uuid, date) to service_role;
grant execute on function public.situacao_plano() to authenticated;

-- Além do papel e do plano, o navegador também não altera a data de criação, o pagamento nem o elo com o Asaas
create or replace function public.protege_papel_e_plano()
returns trigger language plpgsql security invoker set search_path = public, pg_temp as $$
begin
  -- Só vale para acessos vindos do navegador
  if current_user not in ('anon', 'authenticated') then
    return new;
  end if;

  -- get_my_role() lê o papel gravado, sem passar pelas regras de acesso da tabela
  if public.get_my_role() = 'admin' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if coalesce(new.role, 'operador') <> 'operador'
       or coalesce(new.plano, 'gratis') <> 'gratis' then
      raise exception 'Papel ou plano não permitido no cadastro' using errcode = '42501';
    end if;
    new.created_at := now();
    new.pago_ate := null;
    new.asaas_customer_id := null;
  else
    if new.role is distinct from old.role
       or new.plano is distinct from old.plano then
      raise exception 'Papel e plano só podem ser alterados pela administração' using errcode = '42501';
    end if;
    new.created_at := old.created_at;
    new.pago_ate := old.pago_ate;
    new.asaas_customer_id := old.asaas_customer_id;
  end if;

  return new;
end;
$$;
