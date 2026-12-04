/*
	Base de Datos: Inventario JJ Congeminco (Supabase / PostgreSQL)
	Objeto: seg.T_Rol (nuevo rol 'consulta') + asignacion de modulos
	Tipo de Cambio: ALTER + seed - rol de solo visualizacion de mantenimiento y reportes
	Autor: Equipo Desarrollo
	Fecha: 2026-12-03
	Descripcion: Un usuario externo (acviesac@gmail.com) necesita VER las ordenes de
	             mantenimiento (y descargar su PDF) y los reportes (con descarga
	             CSV/Excel), sin escribir nada. Ningun rol encaja: logistica ve saldos,
	             catalogo y movimientos pero no mantenimiento; gerencia y supervision
	             aprueban. Modulos: dashboard (pantalla de inicio), mantenimiento,
	             reportes.

	             Solo lectura garantizada por la BD: las politicas de escritura listan
	             roles explicitos (admin/almacenero/supervision) y 'consulta' no esta
	             en ninguna; la lectura (0046) es para cualquier rol autenticado.

	             PASO 1 SE CORRE A MANO en el SQL Editor del panel de Supabase: la API
	             de migraciones rechaza cualquier SQL que contenga DROP, y ampliar un
	             CHECK exige reemplazarlo. Los pasos 2 y 3 van por apply_migration.
	             Idempotente.
*/

/* 1. (SQL Editor) Ampliar el CHECK de codigos de rol permitidos -------- */
-- ALTER TABLE "seg"."T_Rol" DROP CONSTRAINT IF EXISTS "CHK_T_Rol_Codigo_Permitido";
-- ALTER TABLE "seg"."T_Rol" ADD CONSTRAINT "CHK_T_Rol_Codigo_Permitido"
-- 	CHECK ("Codigo" IN ('admin','gerencia','supervision','almacenero','logistica','consulta'));

/* 2. Crear el rol consulta --------------------------------------------- */
INSERT INTO "seg"."T_Rol" ("Codigo","Nombre","Descripcion")
VALUES ('consulta','Consulta','Visualización de mantenimiento y reportes, con descarga (solo lectura).')
ON CONFLICT ("Codigo") DO NOTHING;

/* 3. Asignar los modulos del rol consulta ------------------------------ */
INSERT INTO "seg"."T_RolModulo" ("IdRol","CodigoModulo")
SELECT r."Id", m."Codigo"
FROM "seg"."T_Rol" r
CROSS JOIN "seg"."T_Modulo" m
WHERE r."Codigo" = 'consulta'
  AND m."Codigo" IN ('dashboard','mantenimiento','reportes')
ON CONFLICT ("IdRol","CodigoModulo") DO NOTHING;
