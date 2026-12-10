# Lo invoca la PC1 por SSH (Makefile) para que esta PC cree/destruya SUS VM.
# También se puede usar a mano:  powershell -File C:\raiz\scripts\remoto.ps1 -Accion up
param(
  [ValidateSet("up", "down", "halt", "status", "rebuild", "provision", "reload")][string]$Accion = "up",
  [string]$Maquina = "",
  [string]$Rama = "main",
  [ValidateSet("tailscale", "lan")][string]$Red = "tailscale"
)
$ErrorActionPreference = "Continue"
$repo = Split-Path -Parent $PSScriptRoot
Set-Location $repo
git fetch --quiet origin
git checkout --quiet $Rama
git pull --quiet --ff-only origin $Rama
$env:RAIZ_PC = (Get-Content "$repo\.raiz-pc" -Raw).Trim()
$env:RAIZ_RED = $Red   # el Vagrantfile reenvía el UDP de WireGuard al gateway si es "lan"
$args_m = @(); if ($Maquina) { $args_m = @($Maquina) }
$inicio = Get-Date
switch ($Accion) {
  "up"        { vagrant up @args_m }
  "down"      { vagrant destroy -f @args_m }
  "halt"      { vagrant halt @args_m }
  "status"    { vagrant status }
  "provision" { vagrant provision @args_m }
  "reload"    { vagrant reload @args_m }
  "rebuild"   { vagrant destroy -f @args_m; vagrant up @args_m }
}
$code = $LASTEXITCODE
Write-Output ("[{0}] {1} {2} terminado en {3:N0} s (código {4})" -f $env:RAIZ_PC, $Accion, $Maquina, ((Get-Date) - $inicio).TotalSeconds, $code)
exit $code
