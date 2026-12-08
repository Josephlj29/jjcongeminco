/*
	Prueba de 0090 - seg.FnContextoUsuario: una sola llamada con el contexto
	completo del usuario autenticado (rol, modulos, almacenes de consumo).
	Corre contra una base con datos reales. Termina con
	RAISE EXCEPTION 'ROLLBACK DE PRUEBA' a proposito: no persiste nada.
*/
DO $$
DECLARE
	vAdmin UUID;
	vAlmacenero UUID;
	vCtx JSONB;
BEGIN
	SELECT u."Id" INTO vAdmin FROM seg."T_Usuario" u JOIN seg."T_Rol" r ON r."Id" = u."IdRol"
	WHERE r."Codigo" = 'admin' AND u."Estado" LIMIT 1;
	SELECT u."Id" INTO vAlmacenero FROM seg."T_Usuario" u JOIN seg."T_Rol" r ON r."Id" = u."IdRol"
	WHERE r."Codigo" = 'almacenero' AND u."Estado" LIMIT 1;

	-- 1. Sin sesion: NULL (el servidor lo traduce a "sin sesion activa").
	PERFORM set_config('request.jwt.claims', '{}', TRUE);
	vCtx := seg."FnContextoUsuario"();
	IF vCtx IS NOT NULL THEN RAISE EXCEPTION 'FALLA 1: sin sesion devolvio contexto'; END IF;

	-- 2. Usuario inexistente en seg.T_Usuario (solo en auth): NULL.
	PERFORM set_config('request.jwt.claims', json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::TEXT, TRUE);
	vCtx := seg."FnContextoUsuario"();
	IF vCtx IS NOT NULL THEN RAISE EXCEPTION 'FALLA 2: usuario sin fila en T_Usuario devolvio contexto'; END IF;

	-- 3. Almacenero: mismo rol, modulos y almacenes que las funciones por separado.
	PERFORM set_config('request.jwt.claims', json_build_object('sub', vAlmacenero, 'role', 'authenticated')::TEXT, TRUE);
	vCtx := seg."FnContextoUsuario"();
	IF vCtx->>'Id' IS DISTINCT FROM vAlmacenero::TEXT THEN RAISE EXCEPTION 'FALLA 3a: Id distinto'; END IF;
	IF vCtx->>'Rol' IS DISTINCT FROM seg."FnRolUsuario"() THEN RAISE EXCEPTION 'FALLA 3b: Rol distinto'; END IF;
	IF ARRAY(SELECT jsonb_array_elements_text(vCtx->'Modulos') ORDER BY 1)
		IS DISTINCT FROM ARRAY(SELECT unnest(seg."FnModulosUsuario"()) ORDER BY 1) THEN
		RAISE EXCEPTION 'FALLA 3c: Modulos distintos';
	END IF;
	IF (CASE WHEN jsonb_typeof(vCtx->'UbicacionesConsumo') = 'null' THEN NULL
		ELSE ARRAY(SELECT jsonb_array_elements_text(vCtx->'UbicacionesConsumo')::UUID ORDER BY 1) END)
		IS DISTINCT FROM seg."FnUbicacionesConsumoUsuario"() THEN
		RAISE EXCEPTION 'FALLA 3d: UbicacionesConsumo distintas';
	END IF;
	IF NOT (vCtx ? 'NombreCompleto' AND vCtx ? 'Email') THEN RAISE EXCEPTION 'FALLA 3e: faltan NombreCompleto/Email'; END IF;

	-- 4. Admin: sin restriccion de almacen -> UbicacionesConsumo null.
	PERFORM set_config('request.jwt.claims', json_build_object('sub', vAdmin, 'role', 'authenticated')::TEXT, TRUE);
	vCtx := seg."FnContextoUsuario"();
	IF vCtx->>'Rol' <> 'admin' THEN RAISE EXCEPTION 'FALLA 4a: admin sin rol admin'; END IF;
	IF jsonb_typeof(vCtx->'UbicacionesConsumo') <> 'null' THEN RAISE EXCEPTION 'FALLA 4b: admin con almacenes restringidos'; END IF;

	-- 5. Usuario inactivo: NULL.
	UPDATE seg."T_Usuario" SET "Estado" = FALSE WHERE "Id" = vAlmacenero;
	PERFORM set_config('request.jwt.claims', json_build_object('sub', vAlmacenero, 'role', 'authenticated')::TEXT, TRUE);
	vCtx := seg."FnContextoUsuario"();
	IF vCtx IS NOT NULL THEN RAISE EXCEPTION 'FALLA 5: usuario inactivo devolvio contexto'; END IF;

	RAISE EXCEPTION 'ROLLBACK DE PRUEBA';
END $$;
