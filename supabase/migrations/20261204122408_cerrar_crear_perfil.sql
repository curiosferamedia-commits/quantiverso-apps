-- crear_perfil solo se usa como trigger de auth.users: nadie debe poder llamarla por la API.
revoke execute on function public.crear_perfil() from public, anon, authenticated;
