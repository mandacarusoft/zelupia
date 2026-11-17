param(
  [Parameter(Mandatory=$true)]
  [ValidateSet('start','stop','status','migrate','test','types','seed','env')]
  [string]$Action
)
$ErrorActionPreference = 'Stop'
$repoPath = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$linuxPath = '/mnt/' + $repoPath.Substring(0,1).ToLowerInvariant() + $repoPath.Substring(2).Replace('\','/')
$keeperFile = Join-Path $repoPath '.tools/keeper.pid'
if ($Action -eq 'start') {
  New-Item -ItemType Directory -Force (Join-Path $repoPath '.tools') | Out-Null
  $keeperProcess = $null
  if (Test-Path -LiteralPath $keeperFile) {
    $keeperId = [int](Get-Content -LiteralPath $keeperFile)
    $keeperProcess = Get-CimInstance Win32_Process -Filter "ProcessId=$keeperId" -ErrorAction SilentlyContinue
    if ($keeperProcess -and ($keeperProcess.Name -ne 'wsl.exe' -or -not $keeperProcess.CommandLine.Contains("$linuxPath/scripts/local-keepalive.sh"))) { $keeperProcess = $null }
  }
  if (-not $keeperProcess) {
    $keeperProcess = Start-Process -FilePath "$env:WINDIR/System32/wsl.exe" -ArgumentList ('-d Ubuntu-24.04 --exec bash "{0}/scripts/local-keepalive.sh"' -f $linuxPath) -WindowStyle Hidden -PassThru
    Set-Content -LiteralPath $keeperFile -Value $keeperProcess.Id -Encoding ASCII
  }
}
& wsl -d Ubuntu-24.04 -- bash "$linuxPath/scripts/local-runtime.sh" $Action
if ($LASTEXITCODE -ne 0) { throw "Falha no comando local: $Action" }
if ($Action -eq 'stop' -and (Test-Path -LiteralPath $keeperFile)) {
  $keeperId = [int](Get-Content -LiteralPath $keeperFile)
  $keeperProcess = Get-CimInstance Win32_Process -Filter "ProcessId=$keeperId" -ErrorAction SilentlyContinue
  if ($keeperProcess -and $keeperProcess.Name -eq 'wsl.exe' -and $keeperProcess.CommandLine.Contains("$linuxPath/scripts/local-keepalive.sh")) { Stop-Process -Id $keeperId }
  Remove-Item -LiteralPath $keeperFile
}
