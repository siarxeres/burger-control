-- Cadastro "Minha empresa". Só acrescenta colunas vazias em ajustes_firma; as regras de acesso da tabela
-- continuam valendo: cada pessoa só vê o que é seu, inclusive para administradores (que leem profiles, não esta).
-- Para desfazer: alter table public.ajustes_firma drop column nome_negocio, drop column profissao, drop column cidade,
--   drop column uf, drop column whatsapp;
alter table public.ajustes_firma
  add column nome_negocio   text check (char_length(nome_negocio) between 1 and 60),
  add column profissao      text check (char_length(profissao) between 1 and 40),
  add column cidade         text check (char_length(cidade) between 1 and 60),
  add column uf             text check (uf ~ '^[A-Z]{2}$'),
  add column whatsapp       text check (whatsapp ~ '^[0-9]{10,11}$');
