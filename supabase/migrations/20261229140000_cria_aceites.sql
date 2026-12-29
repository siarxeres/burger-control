-- Aceite dos Termos de Uso e da Política de Privacidade: quem aceitou, qual versão e quando.
-- Só cria uma tabela nova; não altera nenhuma tabela existente.
-- Aplicar ANTES de publicar o código: /novo consulta esta tabela ao abrir.
-- Para desfazer: voltar o código e depois drop table public.aceites;

create table public.aceites (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  versao  text not null check (versao ~ '^\d{4}-\d{2}-\d{2}$'), -- data dos textos
  em      timestamptz not null default now(),
  primary key (user_id, versao)
);

alter table public.aceites enable row level security;

-- Cada pessoa vê e registra só o próprio aceite. Ninguém altera nem apaga pelo app
create policy aceites_select on public.aceites
  for select to authenticated using ((select auth.uid()) = user_id);
create policy aceites_insert on public.aceites
  for insert to authenticated with check ((select auth.uid()) = user_id);

-- O navegador só informa a versão: a pessoa e a data são preenchidas pelo banco
revoke all on public.aceites from anon, authenticated;
grant select, insert (versao) on public.aceites to authenticated;
grant select, insert on public.aceites to service_role;
