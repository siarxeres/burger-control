-- Categorias de compra criadas pela própria pessoa na tela da nota (/novo).
-- Ficam na linha dela em ajustes_firma, que já tem acesso só à própria linha.
-- Para desfazer: alter table public.ajustes_firma drop column categorias;

alter table public.ajustes_firma
  add column categorias text[] not null default '{}' check (cardinality(categorias) <= 50);
