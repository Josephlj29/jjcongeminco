import { useQuery } from "@tanstack/react-query";
import type { KardexFila } from "@congeminco/shared";
import { leerError } from "@/lib/leer-error";

export function useKardex(idProducto: string | null) {
  return useQuery({
    queryKey: ["kardex", idProducto],
    queryFn: async () => {
      const res = await fetch(`/api/kardex/${idProducto}`);
      if (!res.ok) throw new Error(await leerError(res, `Error ${res.status} al cargar kardex`));
      return res.json() as Promise<KardexFila[]>;
    },
    enabled: !!idProducto,
  });
}
