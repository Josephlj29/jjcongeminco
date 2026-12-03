/*
	Prueba de 0088 - unificar duplicados revisados.
	Se corre en UNA transaccion contra el remoto: [ANTES] + 0088 + 0088 (otra vez,
	idempotencia) + [DESPUES]. Termina con RAISE EXCEPTION 'ROLLBACK DE PRUEBA':
	no persiste nada.
*/

-- [ANTES] foto del saldo por grupo (sale + queda) y de las OT afectadas.
CREATE TEMP TABLE "tmp_test_0088" AS
SELECT q."Sku"::TEXT AS "SkuQueda",
	(SELECT COALESCE(sum(ss."CantidadDisponible"), 0) FROM inv."T_SaldoStock" ss
	 WHERE ss."IdProducto" IN (SELECT p."Id" FROM inv."T_Producto" p
		WHERE p."Estado" AND p."Sku" IN (SELECT x.sale FROM (VALUES
			('ESL-0012','ESL-0005'),('ROD-0012','ROD-0011'),('FUS-0007','FUS-0010'),('FRE-0002','FRE-0021'),
			('ROD-0002','ROD-0001'),('HER-0044','HER-0016'),('HER-0014','HER-0019'),('FUS-0006','FUS-0014'),
			('FUS-0012','FUS-0014'),('FIL-0019','FIL-0020'),('FIL-0018','FIL-0020'),('MUE-0015','MUE-0020'),
			('FUS-0004','FUS-0011')) x(sale, queda) WHERE x.queda = q."Sku"::TEXT
			UNION ALL SELECT q."Sku"::TEXT))) AS "SaldoGrupo",
	(SELECT count(*) FROM inv."T_DocumentoInventario" d WHERE d."TipoDocumento"::TEXT = 'ajuste') AS "Ajustes"
FROM inv."T_Producto" q
WHERE q."Estado" AND q."Sku" IN ('ESL-0005','ROD-0011','FUS-0010','FRE-0021','ROD-0001','HER-0016',
	'HER-0019','FUS-0014','FIL-0020','MUE-0020','FUS-0011');

-- (aqui se pega 0088 dos veces)

-- [DESPUES]
DO $$
DECLARE
	vMal TEXT;
	vN INT;
BEGIN
	-- 1. Los 13 que salen estan dados de baja y apuntan al que queda.
	SELECT count(*) INTO vN
	FROM (VALUES
		('ESL-0012','ESL-0005'),('ROD-0012','ROD-0011'),('FUS-0007','FUS-0010'),('FRE-0002','FRE-0021'),
		('ROD-0002','ROD-0001'),('HER-0044','HER-0016'),('HER-0014','HER-0019'),('FUS-0006','FUS-0014'),
		('FUS-0012','FUS-0014'),('FIL-0019','FIL-0020'),('FIL-0018','FIL-0020'),('MUE-0015','MUE-0020'),
		('FUS-0004','FUS-0011')) x(sale, queda)
	JOIN inv."T_Producto" s ON s."Sku" = x.sale AND s."Estado"
	JOIN inv."T_Producto" q ON q."Sku" = x.queda AND q."Estado"
	WHERE s."DadoDeBaja" AND s."IdProductoUnificado" = q."Id" AND NOT q."DadoDeBaja"
		AND s."UsuarioBaja" = 'MIGRACION-0088';
	IF vN <> 13 THEN RAISE EXCEPTION 'FALLO 1: % de 13 bajas correctas', vN; END IF;

	-- 2. Los que salen quedan en saldo 0.
	SELECT string_agg(p."Sku"::TEXT, ', ') INTO vMal
	FROM inv."T_Producto" p JOIN inv."T_SaldoStock" ss ON ss."IdProducto" = p."Id"
	WHERE p."UsuarioBaja" = 'MIGRACION-0088' AND ss."CantidadDisponible" <> 0;
	IF vMal IS NOT NULL THEN RAISE EXCEPTION 'FALLO 2: con saldo despues de la baja: %', vMal; END IF;

	-- 3. El saldo del grupo se conserva entero en el que queda.
	SELECT string_agg(t."SkuQueda" || ' ' || t."SaldoGrupo" || '<>' || COALESCE(n.saldo, 0), ', ') INTO vMal
	FROM "tmp_test_0088" t
	LEFT JOIN LATERAL (SELECT sum(ss."CantidadDisponible") saldo FROM inv."T_SaldoStock" ss
		JOIN inv."T_Producto" p ON p."Id" = ss."IdProducto" WHERE p."Sku" = t."SkuQueda" AND p."Estado") n ON TRUE
	WHERE t."SaldoGrupo" <> COALESCE(n.saldo, 0);
	IF vMal IS NOT NULL THEN RAISE EXCEPTION 'FALLO 3: saldo no conservado: %', vMal; END IF;

	-- 4. Exactamente 2 ajustes nuevos (salida + entrada, una ubicacion) aunque 0088 corra dos veces.
	SELECT count(*) - (SELECT max("Ajustes") FROM "tmp_test_0088") INTO vN
	FROM inv."T_DocumentoInventario" d WHERE d."TipoDocumento"::TEXT = 'ajuste';
	IF vN <> 2 THEN RAISE EXCEPTION 'FALLO 4: % ajustes nuevos (se esperaban 2)', vN; END IF;

	-- 5. Ninguna OT abierta usa un producto dado de baja.
	SELECT string_agg(DISTINCT o."NumeroOrden"::TEXT, ', ') INTO vMal
	FROM inv."T_OrdenMantenimientoRepuesto" rp
		JOIN inv."T_OrdenMantenimiento" o ON o."Id" = rp."IdOrdenMantenimiento"
		JOIN inv."T_Producto" p ON p."Id" = rp."IdProducto"
	WHERE rp."Estado" AND o."Estado" AND o."Situacion"::TEXT = 'abierta' AND p."DadoDeBaja";
	IF vMal IS NOT NULL THEN RAISE EXCEPTION 'FALLO 5: OT abiertas con productos de baja: %', vMal; END IF;

	-- 6. Nombres y codigos.
	SELECT count(*) INTO vN FROM inv."T_Producto" p WHERE p."Estado" AND (
		(p."Sku" = 'ROD-0001' AND p."Nombre" = 'Rodamiento interior posterior KOYO / JTEKT') OR
		(p."Sku" = 'HER-0016' AND p."Nombre" = 'Alicate de corte - TOTAL') OR
		(p."Sku" = 'HER-0019' AND p."Nombre" = 'Alicate mecánico TRUPER') OR
		(p."Sku" = 'FIL-0020' AND p."Nombre" = 'Filtro de aire HLC / OIP / IHP') OR
		(p."Sku" = 'LUB-0001' AND p."Nombre" = 'Aceite de motor 15w40 CAT') OR
		(p."Sku" = 'FIL-0024' AND p."CodigoProductoProveedor" IS NULL) OR
		(p."Sku" = 'TRA-0008' AND p."CodigoProductoProveedor" IS NULL));
	IF vN <> 7 THEN RAISE EXCEPTION 'FALLO 6: % de 7 correcciones de nombre/codigo', vN; END IF;

	-- 7. Los que salen ya no se ven en el catalogo normal.
	SELECT count(*) INTO vN FROM inv."V_Producto_StockConsolidado" v
	WHERE v."IdProducto" IN (SELECT p."Id" FROM inv."T_Producto" p WHERE p."UsuarioBaja" = 'MIGRACION-0088');
	IF vN <> 0 THEN RAISE EXCEPTION 'FALLO 7: % dados de baja siguen visibles', vN; END IF;

	RAISE EXCEPTION 'ROLLBACK DE PRUEBA: 0088 OK (7 escenarios)';
END $$;
