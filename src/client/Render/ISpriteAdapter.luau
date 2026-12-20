--!strict
-- Interfaz de sprites 2.5D para enemigos y props (cliente).
-- Los jugadores siguen usando BillboardGui directamente (contrato TAREAS_FASE1).
--
-- Contrato:
--   adapter:acquire(spriteId, atlas) -> handle
--   adapter:setFrame(handle, col, row, flipX)
--   adapter:release(handle)
--   adapter:commit(positions)   -- un solo workspace:BulkMoveTo por frame
--   adapter:destroy()

-- Hoja de sprites. Los tres primeros campos son el contrato base.
-- Los dos opcionales son extensiones necesarias para implementar lo pedido:
--   pixelSize: tamano total de la hoja en pixeles. Solo lo usa Billboard (ImageRectOffset/Size
--              van en px y Roblox no expone el tamano de una imagen de forma sincrona). Por defecto 512x512.
--   mirrorAssetId: la misma hoja espejada horizontalmente. Lo usa flipX en ambos adapters.
--              Sin ella, flipX no cambia la imagen (ver QuadTextureAdapter).
export type Atlas = {
	assetId: string,
	cols: number,
	rows: number,
	frameStuds: number,
	pixelSize: Vector2?,
	mirrorAssetId: string?,
}

-- Handle opaco: indice interno del pool del adapter.
export type Handle = number

export type Adapter = {
	acquire: (self: Adapter, spriteId: string, atlas: Atlas) -> Handle,
	setFrame: (self: Adapter, handle: Handle, col: number, row: number, flipX: boolean) -> (),
	release: (self: Adapter, handle: Handle) -> (),
	commit: (self: Adapter, positions: { [Handle]: Vector3 }) -> (),
	destroy: (self: Adapter) -> (),
}

export type Kind = "Quad" | "Billboard"

local ISpriteAdapter = {}

-- Crea un adapter. `parent` debe estar dentro de Workspace (BulkMoveTo solo mueve partes del mundo).
-- `prewarm` pre-asigna piezas del pool para no crearlas durante el juego.
-- Los modulos concretos se cargan al llamar (no al cargar este archivo) para evitar dependencias circulares.
function ISpriteAdapter.create(kind: Kind, parent: Instance, prewarm: number?): Adapter
	if kind == "Quad" then
		local QuadTextureAdapter = require(script.Parent.QuadTextureAdapter)
		return QuadTextureAdapter.new(parent, prewarm)
	elseif kind == "Billboard" then
		local BillboardAdapter = require(script.Parent.BillboardAdapter)
		return BillboardAdapter.new(parent, prewarm)
	end
	error(string.format("ISpriteAdapter.create: kind desconocido '%s'", tostring(kind)))
end

return ISpriteAdapter
