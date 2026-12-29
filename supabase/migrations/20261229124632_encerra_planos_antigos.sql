-- Encerra a venda dos planos antigos e faz o banco recusar lançamentos de quem terminou o teste ou venceu.
-- Não altera nem apaga lançamentos, contas ou assinaturas existentes. Quem já tem um plano antigo continua como está.
-- Para desfazer:
--   update public.planos set ativo = true where id in ('starter', 'pro', 'enterprise');
--   drop policy so_com_plano on public.receitas; (e em despesas, despesas_pessoais e agendamentos)
--   drop function public.pode_lancar(); e voltar usar_ia() à versão de 20261229115956.

update public.planos set ativo = false where id in ('starter', 'pro', 'enterprise');

-- Mesma regra das telas: administração, planos antigos, teste e assinatura em dia podem lançar
create function public.pode_lancar()
returns boolean language sql stable security invoker set search_path = '' as $$
  select coalesce(public.situacao_plano() ->> 'estado' in ('livre', 'teste', 'pago'), false);
$$;
revoke execute on function public.pode_lancar() from public, anon;
grant execute on function public.pode_lancar() to authenticated;

-- "restrictive": soma-se às regras que já existem, sem substituir nenhuma. Ver, corrigir e apagar continuam livres
create policy so_com_plano on public.receitas          as restrictive for insert to authenticated with check ((select public.pode_lancar()));
create policy so_com_plano on public.despesas          as restrictive for insert to authenticated with check ((select public.pode_lancar()));
create policy so_com_plano on public.despesas_pessoais as restrictive for insert to authenticated with check ((select public.pode_lancar()));
create policy so_com_plano on public.agendamentos      as restrictive for insert to authenticated with check ((select public.pode_lancar()));

-- O teste passa a ser de 14 dias nos dois endereços (antes, a leitura por IA valia 30 dias no app antigo)
create or replace function public.usar_ia(p_user uuid)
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
    if now() < public.fim_do_teste(p.created_at, 14) then v_limite := 30; else v_limite := 0; end if;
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
