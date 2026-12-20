--!strict
-- Solo para el build de benchmark (bench.project.json). Espera 5 s a que cargue el mapa y luego
-- compara Quad vs Billboard con 250 enemigos, mostrando el resultado en pantalla (sirve en el celular).
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local scripts = player:WaitForChild("PlayerScripts")
local client = scripts:WaitForChild("Client")
local SpriteBenchmark = require(client:WaitForChild("Bench"):WaitForChild("SpriteBenchmark") :: any)

task.wait(5)
SpriteBenchmark.runBoth({ count = 250, seconds = 20, showOnScreen = true })
