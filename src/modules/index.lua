--[[
	index.lua — qué módulos carga el menú.

	Agregar un módulo = crear el archivo en su categoría + una línea acá.
	(Con el loader HTTP no se puede listar un directorio; el índice es la
	versión honesta de "descubrimiento automático".)
]]

return {
	"combat/killaura",
	"movement/speed",
	"visual/esp",
	"world/filtros",
	"world/sky",
	"misc/antiafk",
}
