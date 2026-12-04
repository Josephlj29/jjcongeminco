/*
	Prueba de 0089 - rol consulta (solo lectura de mantenimiento y reportes).
	Correr despues de aplicar 0089. Termina con RAISE EXCEPTION 'ROLLBACK DE PRUEBA'.
*/
DO $$
DECLARE
	vModulos TEXT;
	vEscribe TEXT;
BEGIN
	-- 1. El rol existe con exactamente sus 3 modulos.
	SELECT string_agg(rm."CodigoModulo", ',' ORDER BY rm."CodigoModulo") INTO vModulos
	FROM seg."T_Rol" r JOIN seg."T_RolModulo" rm ON rm."IdRol" = r."Id"
	WHERE r."Codigo" = 'consulta' AND r."Estado";
	IF vModulos IS DISTINCT FROM 'dashboard,mantenimiento,reportes' THEN
		RAISE EXCEPTION 'FALLO 1: modulos de consulta = %', vModulos;
	END IF;

	-- 2. Ninguna politica que no sea de lectura menciona al rol consulta.
	SELECT string_agg(schemaname || '.' || tablename || '.' || policyname, ', ') INTO vEscribe
	FROM pg_policies
	WHERE cmd <> 'SELECT' AND schemaname IN ('inv', 'seg', 'mant', 'public')
		AND (coalesce(qual, '') || coalesce(with_check, '')) ILIKE '%consulta%';
	IF vEscribe IS NOT NULL THEN
		RAISE EXCEPTION 'FALLO 2: politicas de escritura que incluyen consulta: %', vEscribe;
	END IF;

	RAISE EXCEPTION 'ROLLBACK DE PRUEBA: 0089 OK (2 escenarios)';
END $$;
