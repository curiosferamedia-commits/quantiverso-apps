-- Base de datos global de Quantiverso (la madre). Parte 3:
--  - perfil con nombre y foto al entrar con Google
--  - rol admin_quantiverso para dar de alta y publicar apps desde la app (además de service_role)
--  - función registrar_app para dar de alta una app con sus 5 valores en un solo paso
--  - catálogo inicial de partículas (el del prototipo con marca)

-- 1. Perfil: Google entrega full_name / name / avatar_url en raw_user_meta_data
alter table public.perfiles add column foto_url text check (foto_url is null or foto_url ~ '^https://');

create or replace function public.crear_perfil() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.perfiles (id, nombre, foto_url)
  values (
    new.id,
    left(coalesce(
      nullif(new.raw_user_meta_data ->> 'nombre', ''),
      nullif(new.raw_user_meta_data ->> 'full_name', ''),
      nullif(new.raw_user_meta_data ->> 'name', ''),
      split_part(new.email, '@', 1)
    ), 80),
    nullif(new.raw_user_meta_data ->> 'avatar_url', '')
  );
  return new;
end $$;

-- 2. ¿La persona conectada es admin de Quantiverso?
create function public.es_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.roles_globales
    where usuario_id = auth.uid() and rol = 'admin_quantiverso'
  )
$$;
revoke execute on function public.es_admin() from public;
grant execute on function public.es_admin() to authenticated;

-- Los admin ven y gestionan todo el registro (también borradores y columnas privadas)
create policy "admin: todo" on public.sistemas_solares for all to authenticated using (public.es_admin()) with check (public.es_admin());
create policy "admin: todo" on public.apps for all to authenticated using (public.es_admin()) with check (public.es_admin());
create policy "admin: todo" on public.app_valores for all to authenticated using (public.es_admin()) with check (public.es_admin());
create policy "admin: todo" on public.metricas_publicas for all to authenticated using (public.es_admin()) with check (public.es_admin());
create policy "admin: todo" on public.particulas for all to authenticated using (public.es_admin()) with check (public.es_admin());
-- Permisos de tabla para que las políticas de admin funcionen; anon sigue solo con lectura
grant insert, update, delete on public.sistemas_solares, public.apps, public.app_valores,
  public.metricas_publicas, public.particulas to authenticated;
-- La lectura completa de apps (borradores, client_id) solo la da la función de abajo o service_role:
-- authenticated mantiene solo las columnas públicas de la migración anterior.

-- 3. Alta de una app en un paso. La deja en borrador; publicar = update estado a 'publicada'.
create function public.registrar_app(
  p_slug text, p_nombre text, p_descripcion text,
  p_sistema_solar text, p_particula_principal text, p_valores text[],
  p_color_primario text, p_url text, p_oauth_client_id text default null,
  p_endpoint_borrado text default null, p_version text default null
) returns text
language plpgsql security definer set search_path = '' as $$
begin
  -- admin conectado, clave service_role, o el editor SQL del panel (sin JWT). Ojo: dentro de una
  -- función security definer current_user es el dueño, por eso se mira auth.role() y session_user.
  if not (public.es_admin() or auth.role() = 'service_role' or (auth.role() is null and session_user = 'postgres')) then
    raise exception 'Solo un admin de Quantiverso puede dar de alta apps';
  end if;
  if coalesce(array_length(p_valores, 1), 0) <> 5 then
    raise exception 'Una app necesita exactamente 5 partículas de valores';
  end if;
  insert into public.apps (slug, nombre, descripcion, sistema_solar, particula_principal, color_primario,
                           url, oauth_client_id, endpoint_borrado, version, version_fecha)
  values (p_slug, p_nombre, p_descripcion, p_sistema_solar, p_particula_principal, p_color_primario,
          p_url, p_oauth_client_id, p_endpoint_borrado, p_version, case when p_version is null then null else current_date end);
  insert into public.app_valores (app_slug, particula, orden)
  select p_slug, v, o::smallint from unnest(p_valores) with ordinality as t(v, o);
  return p_slug;
end $$;
revoke execute on function public.registrar_app from public;
grant execute on function public.registrar_app to authenticated, service_role;

-- 4. Catálogo inicial de partículas (casilla de un elemento real de la tabla periódica)
insert into public.particulas (simbolo, numero_atomico, nombre, significado, color) values
  ('Br', 35, 'Branding', 'Crear y cuidar la identidad de una marca', '#e4572e'),
  ('Cu', 29, 'Cuentas', 'Ingresos, gastos y facturas', '#f3a712'),
  ('Ti', 22, 'Tiempo', 'Organizar el día y los plazos', '#7b8cde'),
  ('S', 16, 'Salud', 'Cuidarse y seguir hábitos sanos', '#3ddc97'),
  ('Es', 99, 'Aprendizaje', 'Estudiar y practicar', '#4cc9f0'),
  ('Hg', 80, 'Hogar', 'Casa, compras y tareas domésticas', '#a8c686'),
  ('Cr', 24, 'Creatividad', 'Crear cosas nuevas', '#b388ff'),
  ('Pr', 59, 'Privacidad', 'Tus datos son tuyos', '#669bbc'),
  ('Cm', 96, 'Comunidad', 'Hacer cosas con otras personas', '#ff7ac6'),
  ('Au', 79, 'Automatización', 'Que las tareas repetidas se hagan solas', '#ffd166'),
  ('Cl', 17, 'Claridad', 'Entender las cosas a la primera', '#9aa5b1'),
  ('Ds', 110, 'Exploración', 'Descubrir lo que no conocías', '#06d6a0');
