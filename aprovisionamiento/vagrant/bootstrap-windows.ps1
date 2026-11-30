# Bootstrap mínimo del nodo Windows Server 2025 (lo ejecuta Vagrant por WinRM).
# Deja: perfil de red privado, ICMP y WinRM abiertos para el laboratorio,
# y rutas persistentes hacia las otras sedes por el gateway local. Idempotente.
param([Parameter(Mandatory = $true)][string]$Gateway)
$ErrorActionPreference = "Stop"

Get-NetConnectionProfile | Where-Object NetworkCategory -ne "DomainAuthenticated" |
  Set-NetConnectionProfile -NetworkCategory Private

Enable-NetFirewallRule -Name "FPS-ICMP4-ERQ-In" -ErrorAction SilentlyContinue
Get-NetFirewallRule -Name "WINRM-HTTP-In-TCP*" -ErrorAction SilentlyContinue |
  Set-NetFirewallRule -RemoteAddress Any -Profile Any

# Rutas persistentes hacia las otras sedes. Si la ruta correcta ya existe se deja intacta;
# solo se corrige un prefijo que falte o que apunte a otro siguiente salto.
$ifGw = (Find-NetRoute -RemoteIPAddress $Gateway | Where-Object InterfaceIndex | Select-Object -First 1).InterfaceIndex
foreach ($prefijo in @("10.0.0.0/8", "100.64.0.0/10")) {
  $correcta = Get-NetRoute -DestinationPrefix $prefijo -NextHop $Gateway -PolicyStore PersistentStore -ErrorAction SilentlyContinue
  if (-not $correcta) {
    foreach ($almacen in @("PersistentStore", "ActiveStore")) {
      Get-NetRoute -DestinationPrefix $prefijo -PolicyStore $almacen -ErrorAction SilentlyContinue |
        Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
    }
    New-NetRoute -DestinationPrefix $prefijo -InterfaceIndex $ifGw -NextHop $Gateway | Out-Null
  }
}
Write-Output "bootstrap RAIZ listo en $env:COMPUTERNAME"
