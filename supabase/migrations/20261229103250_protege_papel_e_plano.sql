-- Impede que um usuário comum mude o próprio papel (role) ou plano em profiles.
-- Continuam podendo mudar: administradores e o servidor (webhook do Asaas, painel do Supabase).
-- Para desfazer:
--   drop trigger protege_papel_e_plano on public.profiles;
--   drop function public.protege_papel_e_plano();

create or replace function public.protege_papel_e_plano()
returns trigger
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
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
  elsif new.role is distinct from old.role
     or new.plano is distinct from old.plano then
    raise exception 'Papel e plano só podem ser alterados pela administração' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke execute on function public.protege_papel_e_plano() from public, anon, authenticated;

create trigger protege_papel_e_plano
before insert or update on public.profiles
for each row execute function public.protege_papel_e_plano();
