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

foreach ($r in @(@("10.0.0.0", "255.0.0.0"), @("100.64.0.0", "255.192.0.0"))) {
  # En PowerShell 5.1 con ErrorActionPreference=Stop, el stderr de un comando nativo es un error
  # terminante: si la ruta aun no existe, "route delete" abortaba el bootstrap. Se aisla en cmd.
  cmd /c "route delete $($r[0]) >nul 2>&1"
  route -p add $r[0] mask $r[1] $Gateway | Out-Null
}
Write-Output "bootstrap RAIZ listo en $env:COMPUTERNAME"
