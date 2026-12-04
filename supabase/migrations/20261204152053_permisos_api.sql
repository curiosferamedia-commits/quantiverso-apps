-- Permisos explícitos para la API. Los proyectos nuevos de Supabase ya no dan select/insert/update
-- por defecto a anon y authenticated, así que cada tabla declara lo que expone (RLS sigue filtrando filas).
-- TRUNCATE, TRIGGER y REFERENCES no se usan desde la API y TRUNCATE se salta RLS: fuera.
revoke truncate, trigger, references on all tables in schema public from anon, authenticated;

grant select, insert, update on public.perfiles to authenticated;
grant select on public.roles_globales to authenticated;
grant select, insert, update on public.consentimientos to authenticated;
grant select on public.borrados_cuenta to authenticated;

grant select on public.particulas, public.sistemas_solares, public.app_valores, public.metricas_publicas
  to anon, authenticated;
grant select on public.apps_publicas to anon, authenticated;
-- public.apps: solo columnas públicas (ya concedidas en registro_apps)
