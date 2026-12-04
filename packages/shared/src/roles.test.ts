import { describe, it, expect } from "vitest";
import { puede, puedeVerModulo, MODULOS, PERMISOS, ROLES } from "./roles";

describe("puede", () => {
  it("admin puede administrar el catálogo", () => {
    expect(puede(ROLES.ADMIN, "catalogoAdmin")).toBe(true);
  });

  it("almacenero NO puede administrar el catálogo (solo admin)", () => {
    expect(puede(ROLES.ALMACENERO, "catalogoAdmin")).toBe(false);
  });

  it("almacenero puede escribir productos", () => {
    expect(puede(ROLES.ALMACENERO, "productoEscritura")).toBe(true);
  });

  it("logistica (solo lectura) no puede escribir nada", () => {
    expect(puede(ROLES.LOGISTICA, "productoEscritura")).toBe(false);
    expect(puede(ROLES.LOGISTICA, "documentoEscritura")).toBe(false);
  });

  it("consulta (solo visualización de mantenimiento y reportes) no tiene ningún permiso de escritura", () => {
    expect(ROLES.CONSULTA).toBe("consulta");
    for (const permiso of Object.keys(PERMISOS) as (keyof typeof PERMISOS)[]) {
      expect(puede(ROLES.CONSULTA, permiso)).toBe(false);
    }
  });

  it("dar de baja un producto con historial es solo de admin", () => {
    expect(puede(ROLES.ADMIN, "productoBaja")).toBe(true);
    expect(puede(ROLES.ALMACENERO, "productoBaja")).toBe(false);
    expect(puede(ROLES.SUPERVISION, "productoBaja")).toBe(false);
    expect(puede(ROLES.GERENCIA, "productoBaja")).toBe(false);
    expect(puede(ROLES.LOGISTICA, "productoBaja")).toBe(false);
  });

  it("rol null/undefined nunca puede", () => {
    expect(puede(null, "productoEscritura")).toBe(false);
    expect(puede(undefined, "catalogoAdmin")).toBe(false);
  });

  it("reabrir una OT ya cerrada es solo de admin", () => {
    // Devolver a abierta una OT "por aprobar" lo puede hacer el aprobador
    // (gerencia y supervisión incluidos), pero deshacer un CIERRE es otra cosa:
    // una orden cerrada es terminal para el resto de los roles.
    expect(puede(ROLES.ADMIN, "ordenReabrirCerrada")).toBe(true);
    expect(puede(ROLES.GERENCIA, "ordenReabrirCerrada")).toBe(false);
    expect(puede(ROLES.SUPERVISION, "ordenReabrirCerrada")).toBe(false);
    expect(puede(ROLES.ALMACENERO, "ordenReabrirCerrada")).toBe(false);
    expect(puede(ROLES.LOGISTICA, "ordenReabrirCerrada")).toBe(false);
  });

  it("gerencia y supervisión sí devuelven a abierta una OT por aprobar", () => {
    expect(puede(ROLES.GERENCIA, "requerimientoAprobar")).toBe(true);
    expect(puede(ROLES.SUPERVISION, "requerimientoAprobar")).toBe(true);
  });

  it("corregir un documento ya registrado es solo de admin", () => {
    // Anular/rehacer un documento confirmado toca el ledger y la valorización:
    // no alcanza con poder registrarlo (almacenero y supervisión sí pueden).
    expect(puede(ROLES.ADMIN, "documentoCorregir")).toBe(true);
    expect(puede(ROLES.ALMACENERO, "documentoCorregir")).toBe(false);
    expect(puede(ROLES.SUPERVISION, "documentoCorregir")).toBe(false);
    expect(puede(ROLES.GERENCIA, "documentoCorregir")).toBe(false);
    expect(puede(ROLES.LOGISTICA, "documentoCorregir")).toBe(false);
  });

  it("el historial de documentos es solo de admin", () => {
    // Es la puerta para corregir o anular documentos viejos: mismo alcance que
    // documentoCorregir, aunque otros roles vean el módulo Movimientos.
    expect(puede(ROLES.ADMIN, "documentoHistorial")).toBe(true);
    expect(puede(ROLES.ALMACENERO, "documentoHistorial")).toBe(false);
    expect(puede(ROLES.SUPERVISION, "documentoHistorial")).toBe(false);
    expect(puede(ROLES.GERENCIA, "documentoHistorial")).toBe(false);
    expect(puede(ROLES.LOGISTICA, "documentoHistorial")).toBe(false);
  });

  it("separación de funciones: crear vs aprobar requerimientos", () => {
    // almacenero crea pero no aprueba; gerencia aprueba pero no crea.
    expect(puede(ROLES.ALMACENERO, "requerimientoCrear")).toBe(true);
    expect(puede(ROLES.ALMACENERO, "requerimientoAprobar")).toBe(false);
    expect(puede(ROLES.GERENCIA, "requerimientoAprobar")).toBe(true);
    expect(puede(ROLES.GERENCIA, "requerimientoCrear")).toBe(false);
  });
});

describe("puedeVerModulo", () => {
  it("true cuando el módulo está en la lista", () => {
    expect(puedeVerModulo([MODULOS.DASHBOARD, MODULOS.SALDOS], MODULOS.SALDOS)).toBe(true);
  });

  it("false cuando no está", () => {
    expect(puedeVerModulo([MODULOS.DASHBOARD], MODULOS.REPORTES)).toBe(false);
  });

  it("false con lista null/undefined", () => {
    expect(puedeVerModulo(null, MODULOS.DASHBOARD)).toBe(false);
    expect(puedeVerModulo(undefined, MODULOS.DASHBOARD)).toBe(false);
  });
});
