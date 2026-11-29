# Prepara una PC con Windows (PC2 o PC3) como anfitrión del Proyecto RAÍZ.
# Ejecutar en PowerShell COMO ADMINISTRADOR:
#   Set-ExecutionPolicy -Scope Process Bypass
#   .\bootstrap-windows.ps1 -Pc pc2 -RepoUrl https://github.com/USUARIO/raiz-e00.git -LlavePublica "ssh-ed25519 AAAA... raiz-ansible"
# Idempotente: se puede correr varias veces.
param(
  [Parameter(Mandatory = $true)][ValidateSet("pc2", "pc3")][string]$Pc,
  [Parameter(Mandatory = $true)][string]$RepoUrl,
  [Parameter(Mandatory = $true)][string]$LlavePublica,
  [string]$Destino = "C:\raiz"
)
$ErrorActionPreference = "Stop"

foreach ($id in @("Oracle.VirtualBox", "Hashicorp.Vagrant", "Git.Git", "Tailscale.Tailscale")) {
  winget list -e --id $id | Out-Null
  if ($LASTEXITCODE -ne 0) { winget install -e --id $id --accept-package-agreements --accept-source-agreements }
}
$env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")

# Servidor OpenSSH para que la PC1 orqueste "vagrant up" (punto de entrada único)
if (-not (Get-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0).State.Equals("Installed")) {
  Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0 | Out-Null
}
Set-Service sshd -StartupType Automatic; Start-Service sshd
New-ItemProperty -Path "HKLM:\SOFTWARE\OpenSSH" -Name DefaultShell -PropertyType String -Force `
  -Value "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" | Out-Null
$ak = "C:\ProgramData\ssh\administrators_authorized_keys"
if (-not (Test-Path $ak) -or -not (Select-String -Path $ak -SimpleMatch $LlavePublica -Quiet)) {
  Add-Content -Path $ak -Value $LlavePublica
}
icacls $ak /inheritance:r /grant "Administrators:F" /grant "SYSTEM:F" | Out-Null

# Repositorio (finales de línea LF para que los scripts de Linux no se rompan)
git config --global core.autocrlf false
if (-not (Test-Path "$Destino\.git")) { git clone $RepoUrl $Destino }
Set-Content -Path "$Destino\.raiz-pc" -Value $Pc -NoNewline

Write-Output ""
Write-Output "Listo. Falta:"
Write-Output "  1) Abrir Tailscale e iniciar sesión (invitación del equipo)."
Write-Output "  2) Descargar boxes: vagrant box add bento/debian-13 --provider virtualbox"
if ($Pc -eq "pc3") { Write-Output "     y: vagrant box add gusztavvargadr/windows-server-2025-standard --provider virtualbox" }
Write-Output "  3) Pasar a la Persona 1: nombre de la PC en Tailscale y tu usuario de Windows."
