-- Esquema mínimo para probar `registrar_entrenamiento` sin Supabase:
-- solo las columnas que la función lee o escribe.
create role anon; create role authenticated;
create schema auth;
create table auth.users (id uuid primary key default gen_random_uuid());
create table iniciativa (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id),
  nombre text not null, descripcion text, categoria text,
  activa boolean not null default true,
  creada_en timestamptz not null default now()
);
create table tarea (id uuid primary key default gen_random_uuid(), iniciativa_id uuid references iniciativa (id));
create type tipo_bloque as enum ('top_goal','trabajo_profundo','reactivo','reunion','autocuidado');
create table bloque (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id),
  tarea_id uuid references tarea (id),
  iniciativa_id uuid references iniciativa (id),
  titulo text not null, tipo tipo_bloque not null default 'trabajo_profundo',
  inicio timestamptz not null, fin timestamptz not null,
  real_inicio timestamptz, real_fin timestamptz,
  no_cumplido boolean not null default false
);
