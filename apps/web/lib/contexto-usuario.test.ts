import { describe, it, expect } from "vitest";
import { mapearContextoUsuario } from "./contexto-usuario";

const base = {
  Id: "d44fee21-8fda-4521-a951-0796757a182c",
  Email: "tecnico@ejemplo.com",
  NombreCompleto: "Mantenimiento - Técnicos de Mina",
  Rol: "almacenero",
  Modulos: ["dashboard", "mantenimiento"],
  UbicacionesConsumo: ["0b1c2d3e-0000-4000-8000-000000000001"],
};

describe("mapearContextoUsuario (resultado de seg.FnContextoUsuario)", () => {
  it("mapea el contexto completo al usuario del servidor", () => {
    expect(mapearContextoUsuario(base)).toEqual({
      id: base.Id,
      email: base.Email,
      nombreCompleto: base.NombreCompleto,
      rol: "almacenero",
      modulos: ["dashboard", "mantenimiento"],
      ubicacionesConsumo: ["0b1c2d3e-0000-4000-8000-000000000001"],
    });
  });

  it("UbicacionesConsumo null = sin restricción (se conserva null)", () => {
    expect(mapearContextoUsuario({ ...base, UbicacionesConsumo: null }).ubicacionesConsumo).toBeNull();
  });

  it("Email y NombreCompleto ausentes → null; Modulos ausentes → []", () => {
    const u = mapearContextoUsuario({ Id: base.Id, Rol: "admin" });
    expect(u.email).toBeNull();
    expect(u.nombreCompleto).toBeNull();
    expect(u.modulos).toEqual([]);
  });

  it("NULL (sin sesión o usuario inactivo) → lanza", () => {
    expect(() => mapearContextoUsuario(null)).toThrow();
  });

  it("sin Id o sin Rol → lanza (contexto inválido)", () => {
    expect(() => mapearContextoUsuario({ ...base, Id: undefined })).toThrow();
    expect(() => mapearContextoUsuario({ ...base, Rol: null })).toThrow();
  });
});
