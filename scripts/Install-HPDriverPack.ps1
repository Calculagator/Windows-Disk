<#
.SYNOPSIS
    Installs all INF drivers from a selected model folder.

.DESCRIPTION
    This script is intended to run manually after first boot from the install USB.
    It expects to be copied into the root drivers folder on the USB, alongside
    model subfolders such as 640g5, 440g9, and 660g11.

    The script takes a model folder name as the first positional argument, then
    recursively installs all .inf files from that folder using pnputil.

    Logs are written to the drivers folder with a timestamp:
    - Transcript log (text)
    - CSV results log (per-INF exit status)

.NOTES
    Run as Administrator.
#>

#Requires -RunAsAdministrator

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Model
)

$ErrorActionPreference = "Stop"

$driversRoot = $PSScriptRoot
$modelPath = Join-Path $driversRoot $Model
if (-not (Test-Path $modelPath -PathType Container)) {
    throw "Model folder not found: $modelPath"
}

$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logRoot = $driversRoot

$safeModelName = $Model -replace '[^A-Za-z0-9._-]', '_'
$transcriptPath = Join-Path $logRoot ("DriverInstall_{0}_{1}.log" -f $safeModelName, $stamp)
$resultCsvPath = Join-Path $logRoot ("DriverInstall_{0}_{1}.csv" -f $safeModelName, $stamp)

Write-Host "Model: $Model"
Write-Host "Driver folder: $modelPath"
Write-Host "Log folder: $logRoot"

Start-Transcript -Path $transcriptPath -Force | Out-Null

$results = @()

try {
    Write-Host "Finding INF files..."
    $infFiles = Get-ChildItem -Path $modelPath -Filter "*.inf" -Recurse -File | Sort-Object FullName

    if (-not $infFiles -or $infFiles.Count -eq 0) {
        throw "No INF files found under: $modelPath"
    }

    Write-Host ("Found {0} INF file(s)." -f $infFiles.Count)

    for ($i = 0; $i -lt $infFiles.Count; $i++) {
        $inf = $infFiles[$i]
        $relativePath = $inf.FullName.Substring($modelPath.Length).TrimStart('\\')

        Write-Host ("[{0}/{1}] Installing {2}" -f ($i + 1), $infFiles.Count, $relativePath)

        & pnputil.exe /add-driver "$($inf.FullName)" /install
        $exitCode = $LASTEXITCODE
        if ($exitCode -eq 0) {
            $status = "Success"
        }
        else {
            $status = "Failed"
        }

        $row = [PSCustomObject]@{
            Time = (Get-Date).ToString("s")
            Model = $Model
            RelativePath = $relativePath
            ExitCode = $exitCode
            Status = $status
        }

        $results += $row
        Write-Host ("Result: {0} (ExitCode={1})" -f $status, $exitCode)
    }

    $results | Export-Csv -Path $resultCsvPath -NoTypeInformation -Encoding UTF8

    Write-Host "Install summary"
    $successCount = ($results | Where-Object { $_.Status -eq "Success" }).Count
    $failedCount = ($results | Where-Object { $_.Status -eq "Failed" }).Count

    Write-Host ("Success: {0}" -f $successCount)
    Write-Host ("Failed:  {0}" -f $failedCount)
    Write-Host ("CSV Log: {0}" -f $resultCsvPath)
    Write-Host ("Transcript: {0}" -f $transcriptPath)
    Write-Host "Reboot after completion to ensure all drivers are active."
}
finally {
    Stop-Transcript | Out-Null
}

Write-Host "Done."
