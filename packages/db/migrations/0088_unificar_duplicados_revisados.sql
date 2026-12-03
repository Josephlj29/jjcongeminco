/*
	0088 - Unificar los duplicados confirmados en la revision del catalogo.

	Fuente: POSIBLES_DUPLICADOS_revisado.xlsx (2026-12-02). Se aplica la columna
	"Revision" sobre "Es duplicado": De acuerdo / Corregir SKU que se queda /
	Cambiar a Si / Cambiar a No. Las filas "Revisar" quedan pendientes.

	Por cada par (sale -> queda):
	1. Los repuestos de OT abiertas (aun sin descontar: se descuenta al aprobar)
	   pasan al producto que queda.
	2. El saldo pasa con dos documentos de ajuste confirmados por ubicacion:
	   salida del que sale y entrada al que queda (kardex trazable). El costo de
	   entrada es el costo promedio del que sale; si es 0 va NULL para no
	   ensuciar el costo ni el historico de precios del que queda.
	3. El que sale se da de baja (DadoDeBaja + IdProductoUnificado), con las
	   mismas reglas que FnDarDeBajaProducto (saldo 0, sin requerimientos ni OT
	   abiertas). No se usa la funcion porque exige sesion de admin.
	4. Nombres con las dos marcas, typo "Aveite" y dos codigos de proveedor que
	   eran de otro producto.

	Idempotente: los pares cuyo producto que sale ya esta dado de baja se saltan.
	Unidades: KT/SET son 1 a 1 (ROD-0012 -> ROD-0011, FRE-0002 -> FRE-0021).
*/
DO $$
DECLARE
	vPar RECORD;
	vUbic RECORD;
	vSalida JSONB;
	vEntrada JSONB;
	vFaltan TEXT;
	vNota CONSTANT TEXT := 'Unificacion de duplicados revisados (0088)';
	vPares CONSTANT JSONB := '[
		{"sale":"ESL-0012","queda":"ESL-0005"},{"sale":"ROD-0012","queda":"ROD-0011"},
		{"sale":"FUS-0007","queda":"FUS-0010"},{"sale":"FRE-0002","queda":"FRE-0021"},
		{"sale":"ROD-0002","queda":"ROD-0001"},{"sale":"HER-0044","queda":"HER-0016"},
		{"sale":"HER-0014","queda":"HER-0019"},{"sale":"FUS-0006","queda":"FUS-0014"},
		{"sale":"FUS-0012","queda":"FUS-0014"},{"sale":"FIL-0019","queda":"FIL-0020"},
		{"sale":"FIL-0018","queda":"FIL-0020"},{"sale":"MUE-0015","queda":"MUE-0020"},
		{"sale":"FUS-0004","queda":"FUS-0011"}
	]';
BEGIN
	SELECT string_agg(v.sku, ', ') INTO vFaltan
	FROM (VALUES ('ESL-0005'),('ROD-0011'),('FUS-0010'),('FRE-0021'),('ROD-0001'),('HER-0016'),
		('HER-0019'),('FUS-0014'),('FIL-0020'),('MUE-0020'),('FUS-0011')) v(sku)
	WHERE NOT EXISTS (SELECT 1 FROM inv."T_Producto" p WHERE p."Sku" = v.sku AND p."Estado" AND NOT p."DadoDeBaja");
	IF vFaltan IS NOT NULL THEN
		RAISE EXCEPTION '0088: no existen o estan dados de baja los productos que quedan: %', vFaltan;
	END IF;

	-- 1. OT abiertas: el repuesto pasa al producto que queda.
	UPDATE inv."T_OrdenMantenimientoRepuesto" rp
	SET "IdProducto" = p."IdQueda", "UsuarioModificacion" = 'MIGRACION-0088'
	FROM (SELECT s."Id" AS "IdSale", s."Sku"::TEXT AS "SkuSale", q."Id" AS "IdQueda", q."Sku"::TEXT AS "SkuQueda",
			NULLIF(s."CostoPromedio", 0) AS "Costo"
		FROM jsonb_to_recordset(vPares) v(sale TEXT, queda TEXT)
			JOIN inv."T_Producto" s ON s."Sku" = v.sale AND s."Estado" AND NOT s."DadoDeBaja"
			JOIN inv."T_Producto" q ON q."Sku" = v.queda AND q."Estado" AND NOT q."DadoDeBaja") p, inv."T_OrdenMantenimiento" o
	WHERE rp."IdProducto" = p."IdSale" AND rp."Estado"
		AND o."Id" = rp."IdOrdenMantenimiento" AND o."Estado" AND o."Situacion"::TEXT = 'abierta';

	-- 2. Saldo: un ajuste de salida y uno de entrada por ubicacion.
	FOR vUbic IN
		SELECT DISTINCT ss."IdUbicacion"
		FROM inv."T_SaldoStock" ss JOIN (SELECT s."Id" AS "IdSale", s."Sku"::TEXT AS "SkuSale", q."Id" AS "IdQueda", q."Sku"::TEXT AS "SkuQueda",
			NULLIF(s."CostoPromedio", 0) AS "Costo"
		FROM jsonb_to_recordset(vPares) v(sale TEXT, queda TEXT)
			JOIN inv."T_Producto" s ON s."Sku" = v.sale AND s."Estado" AND NOT s."DadoDeBaja"
			JOIN inv."T_Producto" q ON q."Sku" = v.queda AND q."Estado" AND NOT q."DadoDeBaja") p ON p."IdSale" = ss."IdProducto"
		WHERE ss."CantidadDisponible" <> 0
	LOOP
		SELECT jsonb_agg(jsonb_build_object('IdProducto', p."IdSale", 'Cantidad', ss."CantidadDisponible",
				'Notas', 'Pasa a ' || p."SkuQueda")),
			jsonb_agg(jsonb_build_object('IdProducto', p."IdQueda", 'Cantidad', ss."CantidadDisponible",
				'CostoUnitario', p."Costo", 'Notas', 'Viene de ' || p."SkuSale"))
		INTO vSalida, vEntrada
		FROM inv."T_SaldoStock" ss JOIN (SELECT s."Id" AS "IdSale", s."Sku"::TEXT AS "SkuSale", q."Id" AS "IdQueda", q."Sku"::TEXT AS "SkuQueda",
			NULLIF(s."CostoPromedio", 0) AS "Costo"
		FROM jsonb_to_recordset(vPares) v(sale TEXT, queda TEXT)
			JOIN inv."T_Producto" s ON s."Sku" = v.sale AND s."Estado" AND NOT s."DadoDeBaja"
			JOIN inv."T_Producto" q ON q."Sku" = v.queda AND q."Estado" AND NOT q."DadoDeBaja") p ON p."IdSale" = ss."IdProducto"
		WHERE ss."IdUbicacion" = vUbic."IdUbicacion" AND ss."CantidadDisponible" <> 0;

		IF EXISTS (SELECT 1 FROM jsonb_array_elements(vSalida) e WHERE (e->>'Cantidad')::NUMERIC < 0) THEN
			RAISE EXCEPTION '0088: hay saldo negativo en un producto que sale; revisar antes de unificar.';
		END IF;

		PERFORM inv."FnRegistrarDocumentoInventario"(jsonb_build_object(
			'TipoDocumento', 'ajuste', 'FechaDocumento', current_date,
			'IdUbicacionOrigen', vUbic."IdUbicacion", 'Referencia', vNota,
			'Notas', 'Salida del saldo de los productos duplicados que se dan de baja.',
			'Detalle', vSalida));
		PERFORM inv."FnRegistrarDocumentoInventario"(jsonb_build_object(
			'TipoDocumento', 'ajuste', 'FechaDocumento', current_date,
			'IdUbicacionDestino', vUbic."IdUbicacion", 'Referencia', vNota,
			'Notas', 'Entrada del saldo de los duplicados al producto que queda.',
			'Detalle', vEntrada));
	END LOOP;

	-- 3. Baja, con las reglas de FnDarDeBajaProducto.
	FOR vPar IN SELECT * FROM (SELECT s."Id" AS "IdSale", s."Sku"::TEXT AS "SkuSale", q."Id" AS "IdQueda", q."Sku"::TEXT AS "SkuQueda",
			NULLIF(s."CostoPromedio", 0) AS "Costo"
		FROM jsonb_to_recordset(vPares) v(sale TEXT, queda TEXT)
			JOIN inv."T_Producto" s ON s."Sku" = v.sale AND s."Estado" AND NOT s."DadoDeBaja"
			JOIN inv."T_Producto" q ON q."Sku" = v.queda AND q."Estado" AND NOT q."DadoDeBaja") par ORDER BY par."SkuSale" LOOP
		IF EXISTS (SELECT 1 FROM inv."T_SaldoStock" s WHERE s."IdProducto" = vPar."IdSale" AND s."CantidadDisponible" <> 0) THEN
			RAISE EXCEPTION '0088: % todavia tiene saldo.', vPar."SkuSale";
		END IF;
		IF EXISTS (
			SELECT 1 FROM inv."T_RequerimientoDetalle" d JOIN inv."T_Requerimiento" r ON r."Id" = d."IdRequerimiento"
			WHERE d."IdProducto" = vPar."IdSale" AND d."Estado" AND r."Estado"
				AND r."Situacion"::TEXT IN ('pendiente', 'parcial') AND COALESCE(d."CantidadAtendida", 0) < d."Cantidad"
		) THEN
			RAISE EXCEPTION '0088: % esta en requerimientos sin atender.', vPar."SkuSale";
		END IF;
		IF EXISTS (
			SELECT 1 FROM inv."T_OrdenMantenimientoRepuesto" rp JOIN inv."T_OrdenMantenimiento" o ON o."Id" = rp."IdOrdenMantenimiento"
			WHERE rp."IdProducto" = vPar."IdSale" AND rp."Estado" AND o."Estado" AND o."Situacion"::TEXT = 'abierta'
		) THEN
			RAISE EXCEPTION '0088: % sigue en una OT abierta.', vPar."SkuSale";
		END IF;

		UPDATE inv."T_Producto"
		SET "DadoDeBaja" = TRUE, "FechaBaja" = now(), "UsuarioBaja" = 'MIGRACION-0088',
			"MotivoBaja" = 'Duplicado de ' || vPar."SkuQueda" || ' (revision de catalogo 2026-12)',
			"IdProductoUnificado" = vPar."IdQueda", "UsuarioModificacion" = 'MIGRACION-0088'
		WHERE "Id" = vPar."IdSale";
	END LOOP;

	-- 4. Nombres y codigos.
	UPDATE inv."T_Producto" p
	SET "Nombre" = v.nombre, "UsuarioModificacion" = 'MIGRACION-0088'
	FROM (VALUES
		('ROD-0001', 'Rodamiento interior posterior KOYO / JTEKT'),
		('HER-0016', 'Alicate de corte - TOTAL'),
		('HER-0019', 'Alicate mecánico TRUPER'),
		('FIL-0020', 'Filtro de aire HLC / OIP / IHP'),
		('LUB-0001', 'Aceite de motor 15w40 CAT')
	) v(sku, nombre)
	WHERE p."Sku" = v.sku AND p."Estado" AND p."Nombre" IS DISTINCT FROM v.nombre;

	-- FIL-0024 tenia el 13284 (de otro producto). Su referencia real, 97133-4H000,
	-- ya la tiene FIL-0010 (misma referencia, otra marca): queda sin codigo y el
	-- par FIL-0010 / FIL-0024 pasa a la siguiente revision.
	UPDATE inv."T_Producto"
	SET "CodigoProductoProveedor" = NULL, "UsuarioModificacion" = 'MIGRACION-0088'
	WHERE "Sku" = 'FIL-0024' AND "Estado" AND "CodigoProductoProveedor" = '13284';
	-- TRA-0008 (kit de embrague) tenia el B9752 de los bujes de muelle.
	UPDATE inv."T_Producto"
	SET "CodigoProductoProveedor" = NULL, "UsuarioModificacion" = 'MIGRACION-0088'
	WHERE "Sku" = 'TRA-0008' AND "Estado" AND "CodigoProductoProveedor" = 'B9752';
END $$;
