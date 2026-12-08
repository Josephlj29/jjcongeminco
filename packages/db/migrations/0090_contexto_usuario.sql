/*
	Base de Datos: Inventario JJ Congeminco (Supabase / PostgreSQL)
	Objeto: seg.FnContextoUsuario
	Tipo de Cambio: CREATE - contexto del usuario autenticado en una sola llamada
	Autor: Equipo Desarrollo
	Fecha: 2026-12-08
	Descripcion: El Worker de Cloudflare (plan gratuito) corta las peticiones que
	             pasan de 10 ms de CPU, y cada request autenticado hacia 4 llamadas
	             a Supabase antes de su logica: auth.getUser() (servidor de Auth),
	             T_Usuario+T_Rol, FnModulosUsuario y FnUbicacionesConsumoUsuario.
	             Esta funcion devuelve todo en una sola llamada.

	             Tambien reemplaza a auth.getUser(): PostgREST verifica la firma y el
	             vencimiento del JWT antes de ejecutarla, y auth.uid() sale de ese
	             token ya validado. Token invalido -> PostgREST responde 401; sin
	             sesion o usuario inactivo -> NULL.

	             Devuelve: { Id, Email, NombreCompleto, Rol, Modulos[],
	             UbicacionesConsumo[] | null }. UbicacionesConsumo null = sin
	             restriccion (misma semantica que FnUbicacionesConsumoUsuario).
	             Idempotente.
*/
CREATE OR REPLACE FUNCTION "seg"."FnContextoUsuario"()
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = "seg", "public"
AS $$
	SELECT jsonb_build_object(
		'Id',             u."Id",
		'Email',          au.email,
		'NombreCompleto', u."NombreCompleto",
		'Rol',            r."Codigo",
		'Modulos',        COALESCE((
			SELECT jsonb_agg(rm."CodigoModulo")
			FROM "seg"."T_RolModulo" rm
			WHERE rm."IdRol" = u."IdRol"
		), '[]'::JSONB),
		'UbicacionesConsumo', (
			SELECT jsonb_agg(ru."IdUbicacion" ORDER BY ru."IdUbicacion")
			FROM "seg"."T_RolUbicacionConsumo" ru
			WHERE ru."IdRol" = u."IdRol"
		)
	)
	FROM "seg"."T_Usuario" u
	INNER JOIN "seg"."T_Rol" r ON r."Id" = u."IdRol"
	LEFT JOIN auth.users au ON au.id = u."Id"
	WHERE u."Id" = auth.uid() AND u."Estado" = TRUE;
$$;

COMMENT ON FUNCTION "seg"."FnContextoUsuario"() IS 'Contexto del usuario autenticado en una sola llamada: Id, Email, NombreCompleto, Rol, Modulos y UbicacionesConsumo (null = sin restriccion). NULL si no hay sesion o el usuario esta inactivo. Reemplaza getUser + 3 consultas por request (limite de CPU del Worker).';

REVOKE ALL ON FUNCTION "seg"."FnContextoUsuario"() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION "seg"."FnContextoUsuario"() TO authenticated;
