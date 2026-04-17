[CmdletBinding()]
param(
  [string]$WorkDir = "",
  [string]$ImageName = "hpm-riscv-gcc-linux-x64-builder",
  [string]$ContainerName = "hpm-riscv-gcc-linux-x64-build",
  [int]$Jobs = 8,
  [string]$ToolchainRef = "master",
  [string]$HttpProxy = $env:HTTP_PROXY,
  [string]$HttpsProxy = $env:HTTPS_PROXY
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
if ([string]::IsNullOrWhiteSpace($WorkDir)) {
  $WorkDir = Split-Path -Parent $MyInvocation.MyCommand.Path
}
$WorkDir = (Resolve-Path $WorkDir).Path
$OutDir = Join-Path $WorkDir "out"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$LogName = "build-{0}.log" -f ([DateTime]::UtcNow.ToString("yyyyMMddTHHmmssZ"))
$LogFile = Join-Path $OutDir $LogName

$buildArgs = @("build", "-f", (Join-Path $WorkDir "Dockerfile.builder"), "-t", $ImageName)
if ($HttpProxy) {
  $buildArgs += @("--build-arg", "HTTP_PROXY=$HttpProxy", "--build-arg", "http_proxy=$HttpProxy")
}
if ($HttpsProxy) {
  $buildArgs += @("--build-arg", "HTTPS_PROXY=$HttpsProxy", "--build-arg", "https_proxy=$HttpsProxy")
}
$buildArgs += $WorkDir
& docker @buildArgs
if ($LASTEXITCODE -ne 0) {
  throw "docker build failed: $LASTEXITCODE"
}

$existing = & docker ps -aq -f "name=^$ContainerName$"
if ($existing) {
  & docker rm -f $ContainerName | Out-Null
}

$runArgs = @(
  "run", "--rm",
  "--name", $ContainerName,
  "-v", ("{0}:/work" -f $WorkDir),
  "-v", ("{0}:/out" -f $OutDir)
)
if ($HttpProxy) {
  $runArgs += @("-e", "HTTP_PROXY=$HttpProxy", "-e", "http_proxy=$HttpProxy")
}
if ($HttpsProxy) {
  $runArgs += @("-e", "HTTPS_PROXY=$HttpsProxy", "-e", "https_proxy=$HttpsProxy")
}
$runArgs += @(
  "-e", "JOBS=$Jobs",
  "-e", "RISCV_GNU_TOOLCHAIN_REF=$ToolchainRef",
  $ImageName,
  "/bin/bash", "-lc",
  "set -o pipefail; bash /work/build.sh 2>&1 | tee /out/$LogName"
)

& docker @runArgs
if ($LASTEXITCODE -ne 0) {
  throw "docker run failed: $LASTEXITCODE"
}

Write-Output $LogFile
