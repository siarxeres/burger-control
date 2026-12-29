-- Agenda sem horário repetido: cada horário passa a guardar quanto tempo ocupa, e o banco recusa dois
-- horários da mesma pessoa que se cruzem, mesmo se marcados em dois aparelhos ao mesmo tempo.
-- Aplicar ANTES do código. O app que está no ar continua funcionando com esta mudança.
-- Para desfazer: alter table public.agendamentos drop constraint agendamentos_sem_repetir, drop column minutos;
--   alter table public.ajustes_firma drop column agenda_de, drop column agenda_ate;
create extension if not exists btree_gist with schema extensions;

-- Sem serviço cadastrado, conta 1 hora
alter table public.agendamentos
  add column minutos smallint not null default 60 check (minutos between 1 and 1440);

-- O que já está marcado usa o tempo de Meus serviços
update public.agendamentos a set minutos = s.minutos
  from public.servicos s
 where s.user_id = a.user_id and lower(btrim(s.nome)) = lower(btrim(a.servico));

-- Se já houver horários cruzados, esta linha falha e nada é aplicado: resolver com a pessoa antes
alter table public.agendamentos add constraint agendamentos_sem_repetir
  exclude using gist (
    user_id with =,
    tsrange(data + hora, data + hora + make_interval(mins => minutos)) with &&
  );

-- Horas em que a pessoa atende, para montar os horários livres. Vazio = o app usa 8h às 19h
alter table public.ajustes_firma
  add column agenda_de  smallint check (agenda_de between 0 and 23),
  add column agenda_ate smallint check (agenda_ate between 1 and 24),
  add constraint agenda_horas_em_ordem check (agenda_de < agenda_ate);
