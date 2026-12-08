/**
 * lib/contexto-usuario.ts — Traduce el JSON de seg.FnContextoUsuario (0090) al
 * usuario que consumen los Route Handlers y el layout protegido.
 *
 * Función pura (sin Supabase) para poder probarla: obtenerUsuario() hace la
 * llamada y delega acá. NULL significa sin sesión o usuario inactivo.
 */
import type { RoleCode } from "@congeminco/shared";

export interface ContextoUsuario {
  id: string;
  email: string | null;
  nombreCompleto: string | null;
  rol: RoleCode;
  modulos: string[];
  /** Almacenes de los que puede descontar en una OT; null = sin restricción. */
  ubicacionesConsumo: string[] | null;
}

interface FilaContexto {
  Id?: string | null;
  Email?: string | null;
  NombreCompleto?: string | null;
  Rol?: string | null;
  Modulos?: string[] | null;
  UbicacionesConsumo?: string[] | null;
}

export function mapearContextoUsuario(data: unknown): ContextoUsuario {
  const fila = data as FilaContexto | null;
  if (!fila) throw new Error("Sin sesión activa o usuario inactivo");
  if (!fila.Id || !fila.Rol) throw new Error("Contexto de usuario inválido");

  return {
    id: fila.Id,
    email: fila.Email ?? null,
    nombreCompleto: fila.NombreCompleto ?? null,
    rol: fila.Rol as RoleCode,
    modulos: fila.Modulos ?? [],
    ubicacionesConsumo: fila.UbicacionesConsumo ?? null,
  };
}
