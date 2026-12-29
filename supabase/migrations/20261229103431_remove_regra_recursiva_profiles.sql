-- Esta regra consultava a própria tabela profiles e causava "infinite recursion".
-- A regra profiles_select já dá o mesmo acesso (dono do perfil ou admin).
drop policy if exists admin_select_all_profiles on public.profiles;
