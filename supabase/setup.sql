-- =====================================================================
-- TechNova – Agente de Políticas de RRHH
-- Configuración de Supabase (pgvector) para n8n
-- Modelo de embeddings: Google Gemini gemini-embedding-001 → 3072 dimensiones
-- Ejecutar completo en Supabase: SQL Editor → New query → pegar → Run
--
-- ⚠️ ATENCIÓN: este script BORRA la tabla documents y la función
--    match_documents si ya existen (por ejemplo, si antes se creó la
--    versión con 1536 dimensiones de OpenAI) y las vuelve a crear con
--    3072 dimensiones. Se pierden los documentos cargados: después hay
--    que volver a ejecutar la ingesta.
--    Se puede ejecutar las veces que haga falta.
-- =====================================================================

-- 1) Habilitar la extensión pgvector
create extension if not exists vector with schema extensions;

-- 2) Borrar la versión anterior (si existe)
drop function if exists public.match_documents;
-- Si la función anterior tenía otra firma, también se borra:
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as firma
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'match_documents'
  loop
    execute 'drop function ' || f.firma;
  end loop;
end $$;

drop table if exists public.documents;

-- 3) Tabla donde n8n guarda los fragmentos de los documentos de RRHH
create table public.documents (
  id bigserial primary key,
  content text,            -- texto del fragmento
  metadata jsonb,          -- fuente, sección, nombre de archivo, etc.
  embedding extensions.vector(3072)
);

-- 4) Función de búsqueda por similitud que usa el nodo Supabase Vector Store de n8n
create or replace function public.match_documents (
  query_embedding extensions.vector(3072),
  match_count int default null,
  filter jsonb default '{}'
) returns table (
  id bigint,
  content text,
  metadata jsonb,
  similarity float
)
language plpgsql
as $$
#variable_conflict use_column
begin
  return query
  select
    id,
    content,
    metadata,
    1 - (documents.embedding <=> query_embedding) as similarity
  from public.documents
  where metadata @> filter
  order by documents.embedding <=> query_embedding
  limit match_count;
end;
$$;

-- 4b) Permisos: los proyectos nuevos de Supabase no dan permisos automáticos
--     a las tablas creadas por SQL. Sin esto, n8n da "permission denied for table documents".
grant usage on schema public to service_role;
grant all on table public.documents to service_role;
grant usage, select on all sequences in schema public to service_role;
grant execute on function public.match_documents to service_role;

-- 5) Verificación (opcional)
-- select count(*) as fragmentos from public.documents;
-- select id, metadata->>'fuente' as fuente, left(content, 80) as inicio from public.documents limit 10;
-- select atttypmod as dimensiones from pg_attribute where attrelid = 'public.documents'::regclass and attname = 'embedding';  -- debe dar 3072

-- 6) Para volver a cargar los documentos desde cero sin cambiar la estructura:
-- truncate table public.documents restart identity;
