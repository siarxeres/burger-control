-- Limita os e-mails de criar conta e recuperar senha enviados por /api/conta,
-- para ninguém usar o app para encher a caixa de entrada de outra pessoa.
-- Guarda só um código do e-mail e da conexão (não dá para ler o original) e apaga depois de um dia.
-- Aplicar ANTES de publicar o código.
-- Para desfazer: drop function public.reservar_envio(text, text); drop table public.envios_acesso;
create table public.envios_acesso (
  id     bigint generated always as identity primary key,
  email  text not null,
  origem text not null,
  em     timestamptz not null default now()
);
create index envios_acesso_em on public.envios_acesso (em);
alter table public.envios_acesso enable row level security;
revoke all on public.envios_acesso from anon, authenticated;

-- Devolve verdadeiro e registra o envio quando está dentro dos limites.
-- O limite por conexão é folgado porque, em uma palestra, todos podem usar o mesmo wi-fi
create function public.reservar_envio(p_email text, p_origem text)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtext('envios_acesso'));
  delete from public.envios_acesso where em < now() - interval '1 day';
  if exists (select 1 from public.envios_acesso where email = p_email and em > now() - interval '1 minute')
     or (select count(*) from public.envios_acesso where email = p_email and em > now() - interval '1 hour') >= 5
     or (select count(*) from public.envios_acesso where origem = p_origem and em > now() - interval '1 hour') >= 300
     or (select count(*) from public.envios_acesso where em > now() - interval '1 hour') >= 1000
  then return false; end if;
  insert into public.envios_acesso (email, origem) values (p_email, p_origem);
  return true;
end;
$$;
revoke execute on function public.reservar_envio(text, text) from public, anon, authenticated;
grant execute on function public.reservar_envio(text, text) to service_role;
