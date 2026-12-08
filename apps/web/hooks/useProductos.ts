import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import type {
  CrearProducto,
  ActualizarProducto,
  DarDeBajaProducto,
  ProductoConDetalle,
} from "@congeminco/shared";
import type { ProductoSimilar } from "@/lib/productos-similares";
import { leerError, mensajeDeError } from "@/lib/leer-error";

/* Tipo para la vista consolidada de stock */
export interface ProductoConsolidado {
  IdProducto: string;
  Sku: string;
  NombreProducto: string;
  NombreCategoria: string;
  CodigoUnidad: string;
  StockMinimo: number;
  StockTotal: number;
  BajoMinimo: boolean;
  IdCategoria: string;
  EsGeneral: boolean;
  /* Estos dos ya viajaban en la respuesta (la ruta hace select("*") sobre
     V_Producto_StockConsolidado); faltaba declararlos. Los usa la exportación. */
  CostoPromedio: number;
  CodigoProductoProveedor: string | null;
  /* Baja de productos con historial (0086). Solo llegan en true cuando el
     admin pide ?incluirBaja=true; para el resto la vista ya los excluye. */
  DadoDeBaja?: boolean;
  FechaBaja?: string | null;
  UsuarioBaja?: string | null;
  MotivoBaja?: string | null;
  SkuUnificado?: string | null;
  /* SKU previo a la normalización PREFIJO-NNNN (0087); null en productos nuevos. */
  SkuAnterior?: string | null;
}

/* Parecidos al producto que se está por crear (control de duplicados, 0085).
   Imperativo a propósito: se consulta UNA vez, al pulsar "Crear", no en cada tecla. */
export async function buscarProductosSimilares(params: {
  nombre: string;
  codigo?: string | null;
  excluir?: string | null;
}): Promise<ProductoSimilar[]> {
  const sp = new URLSearchParams({ nombre: params.nombre });
  if (params.codigo) sp.set("codigo", params.codigo);
  if (params.excluir) sp.set("excluir", params.excluir);
  const res = await fetch(`/api/productos/similares?${sp.toString()}`);
  if (!res.ok) {
    const body = (await res.json().catch(() => ({}))) as { error?: string };
    throw new Error(mensajeDeError(res.status, body));
  }
  return res.json() as Promise<ProductoSimilar[]>;
}

interface ProductosParams {
  q?: string;
  bajoMinimo?: boolean;
  /* Solo admin (la API lo ignora para el resto). */
  incluirBaja?: boolean;
}

async function fetchProductos(params: ProductosParams): Promise<ProductoConsolidado[]> {
  const sp = new URLSearchParams();
  if (params.q) sp.set("q", params.q);
  if (params.bajoMinimo) sp.set("bajoMinimo", "true");
  if (params.incluirBaja) sp.set("incluirBaja", "true");

  const qs = sp.toString();
  const res = await fetch(`/api/productos${qs ? `?${qs}` : ""}`);
  if (!res.ok) throw new Error(await leerError(res, `Error ${res.status} al cargar productos`));
  return res.json();
}

export function useProductos(params: ProductosParams = {}) {
  return useQuery({
    queryKey: ["productos", params],
    queryFn: () => fetchProductos(params),
  });
}

/* Producto completo + sus tipos de equipo (para prellenar el form de edición). */
export function useProductoDetalle(id: string | null) {
  return useQuery({
    queryKey: ["productos", "detalle", id],
    enabled: !!id,
    queryFn: async () => {
      const res = await fetch(`/api/productos/${id}`);
      if (!res.ok) throw new Error(await leerError(res, `Error ${res.status} al cargar el producto`));
      return res.json() as Promise<ProductoConDetalle>;
    },
  });
}

/* Invalida productos, saldos y las asociaciones (chips de tipos en la grilla). */
function invalidarProducto(qc: ReturnType<typeof useQueryClient>) {
  void qc.invalidateQueries({ queryKey: ["productos"] });
  void qc.invalidateQueries({ queryKey: ["saldos"] });
  void qc.invalidateQueries({ queryKey: ["tipos-equipo", "asociaciones"] });
}

export function useCrearProducto() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (data: CrearProducto) => {
      const res = await fetch("/api/productos", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(data),
      });
      if (!res.ok) {
        const body = (await res.json().catch(() => ({}))) as { error?: string };
        throw new Error(mensajeDeError(res.status, body));
      }
      return res.json() as Promise<{ Id: string }>;
    },
    onSuccess: () => invalidarProducto(qc),
  });
}

/* Edición completa del producto + su compatibilidad (PUT → FnGuardarProducto). */
export function useEditarProducto() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({ id, data }: { id: string; data: CrearProducto }) => {
      const res = await fetch(`/api/productos/${id}`, {
        method: "PUT",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(data),
      });
      if (!res.ok) {
        const body = (await res.json().catch(() => ({}))) as { error?: string };
        throw new Error(mensajeDeError(res.status, body));
      }
      return res.json() as Promise<{ Id: string }>;
    },
    onSuccess: (_d, vars) => {
      invalidarProducto(qc);
      void qc.invalidateQueries({ queryKey: ["productos", "detalle", vars.id] });
    },
  });
}

export function useActualizarProducto() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({ id, data }: { id: string; data: Partial<ActualizarProducto> }) => {
      const res = await fetch(`/api/productos/${id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(data),
      });
      if (!res.ok) {
        const body = (await res.json().catch(() => ({}))) as { error?: string };
        throw new Error(mensajeDeError(res.status, body));
      }
      return res.json();
    },
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: ["productos"] });
    },
  });
}

/* Dar de baja / reactivar un producto con historial (solo admin, 0086). */
export function useDarDeBajaProducto() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async ({ id, data }: { id: string; data: DarDeBajaProducto }) => {
      const res = await fetch(`/api/productos/${id}/baja`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(data),
      });
      if (!res.ok) {
        const body = (await res.json().catch(() => ({}))) as { error?: string };
        throw new Error(mensajeDeError(res.status, body));
      }
    },
    onSuccess: () => invalidarProducto(qc),
  });
}

export function useReactivarProducto() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (id: string) => {
      const res = await fetch(`/api/productos/${id}/baja`, { method: "DELETE" });
      if (!res.ok) {
        const body = (await res.json().catch(() => ({}))) as { error?: string };
        throw new Error(mensajeDeError(res.status, body));
      }
    },
    onSuccess: () => invalidarProducto(qc),
  });
}

export function useEliminarProducto() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (id: string) => {
      const res = await fetch(`/api/productos/${id}`, { method: "DELETE" });
      if (!res.ok && res.status !== 204) {
        const body = (await res.json().catch(() => ({}))) as { error?: string };
        // 409: el servidor detectó dependencias (race condition entre el check del modal y el submit)
        throw new Error(mensajeDeError(res.status, body));
      }
    },
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: ["productos"] });
      void qc.invalidateQueries({ queryKey: ["saldos"] });
      void qc.invalidateQueries({ queryKey: ["dependencias"] });
    },
  });
}
