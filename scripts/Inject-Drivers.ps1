<#
.SYNOPSIS
    Slipstreams drivers from the current machine into a Windows ISO.

.DESCRIPTION
    This script automates the process of:
    1. Exporting drivers from the current (reference) machine
    2. Extracting ISO contents to a working folder
    3. Prompting user to select which Windows edition (index) to inject drivers into
    4. Injecting drivers into install.wim and boot.wim
    5. Rebuilding the ISO for use with Rufus

.NOTES
    Run this script as Administrator in Windows Terminal.
    Requires: Windows ADK (for oscdimg)
#>

#Requires -RunAsAdministrator

param(
    [Parameter(Mandatory = $false)]
    [string]$IsoPath,
    
    [Parameter(Mandatory = $false)]
    [string]$OutputIso = "$HOME\Downloads\Win11_WithDrivers.iso",
    
    [Parameter(Mandatory = $false)]
    [string]$WorkDir = "$HOME\WinISOWork"
)

$ErrorActionPreference = "Stop"

# Colors for output
function Write-Step { param($msg) Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Success { param($msg) Write-Host "    $msg" -ForegroundColor Green }
function Write-Info { param($msg) Write-Host "    $msg" -ForegroundColor Yellow }
function Write-Err { param($msg) Write-Host "    ERROR: $msg" -ForegroundColor Red }

# Cleanup function
function Cleanup-Mount {
    param([string]$MountDir)
    if (Test-Path $MountDir) {
        Write-Info "Attempting to discard and clean up mount point..."
        dism /Unmount-Image /MountDir:$MountDir /Discard 2>$null
        Remove-Item -Path $MountDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# Check for oscdimg
function Test-Oscdimg {
    $oscdimgPaths = @(
        "${env:ProgramFiles(x86)}\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe",
        "${env:ProgramFiles}\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe"
    )
    
    foreach ($path in $oscdimgPaths) {
        if (Test-Path $path) {
            return $path
        }
    }
    
    # Check if it's in PATH
    $inPath = Get-Command oscdimg -ErrorAction SilentlyContinue
    if ($inPath) {
        return $inPath.Source
    }
    
    return $null
}

# ============================================================================
# MAIN SCRIPT
# ============================================================================

Write-Host "`n" -NoNewline
Write-Host "╔══════════════════════════════════════════════════════════════╗" -ForegroundColor Magenta
Write-Host "║        Windows ISO Driver Injection Script                   ║" -ForegroundColor Magenta
Write-Host "║        Slipstream drivers into Windows Setup                 ║" -ForegroundColor Magenta
Write-Host "╚══════════════════════════════════════════════════════════════╝" -ForegroundColor Magenta

# Check for oscdimg first
Write-Step "Checking prerequisites..."
$oscdimgPath = Test-Oscdimg
if (-not $oscdimgPath) {
    Write-Err "oscdimg.exe not found!"
    Write-Host "    Please install Windows ADK (Deployment Tools):" -ForegroundColor Yellow
    Write-Host "    https://learn.microsoft.com/en-us/windows-hardware/get-started/adk-install" -ForegroundColor Yellow
    exit 1
}
Write-Success "Found oscdimg at: $oscdimgPath"

# Get ISO path if not provided
if (-not $IsoPath) {
    Write-Step "Select Windows ISO file"
    Add-Type -AssemblyName System.Windows.Forms
    $fileBrowser = New-Object System.Windows.Forms.OpenFileDialog
    $fileBrowser.Filter = "ISO files (*.iso)|*.iso"
    $fileBrowser.Title = "Select Windows ISO"
    $fileBrowser.InitialDirectory = "$HOME\Downloads"
    
    if ($fileBrowser.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $IsoPath = $fileBrowser.FileName
    } else {
        Write-Err "No ISO file selected. Exiting."
        exit 1
    }
}

if (-not (Test-Path $IsoPath)) {
    Write-Err "ISO file not found: $IsoPath"
    exit 1
}
Write-Success "Using ISO: $IsoPath"

# Define working directories
$isoContentDir = Join-Path $WorkDir "WinISO"
$mountDir = Join-Path $WorkDir "WinMount"
$driverDir = Join-Path $WorkDir "ExportedDrivers"

# Clean up any previous work
Write-Step "Preparing working directories..."
if (Test-Path $WorkDir) {
    Write-Info "Cleaning up previous working directory..."
    Cleanup-Mount $mountDir
    Remove-Item -Path $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
}

New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null
New-Item -ItemType Directory -Path $mountDir -Force | Out-Null
Write-Success "Working directory: $WorkDir"

# ============================================================================
# STEP 1: Export drivers from current machine
# ============================================================================
Write-Step "Exporting drivers from current machine..."
Write-Info "This may take a few minutes..."

New-Item -ItemType Directory -Path $driverDir -Force | Out-Null
$exportResult = dism /online /export-driver /destination:$driverDir

if ($LASTEXITCODE -ne 0) {
    Write-Err "Failed to export drivers"
    exit 1
}

$driverCount = (Get-ChildItem -Path $driverDir -Directory).Count
Write-Success "Exported $driverCount driver packages"

# ============================================================================
# STEP 2: Mount ISO and copy contents
# ============================================================================
Write-Step "Mounting ISO and copying contents..."

# Mount the ISO
$mountResult = Mount-DiskImage -ImagePath $IsoPath -PassThru
$driveLetter = ($mountResult | Get-Volume).DriveLetter
$isoRoot = "${driveLetter}:"

Write-Info "ISO mounted at $isoRoot"
Write-Info "Copying files (this may take a while)..."

xcopy "$isoRoot\*" $isoContentDir /E /H /I /Q

# Unmount the ISO
Dismount-DiskImage -ImagePath $IsoPath | Out-Null
Write-Success "ISO contents copied to $isoContentDir"

# Remove read-only attributes from WIM files
Write-Info "Removing read-only attributes from WIM files..."
attrib -R "$isoContentDir\sources\install.wim"
attrib -R "$isoContentDir\sources\boot.wim"

# ============================================================================
# STEP 3: Show available editions and prompt for selection
# ============================================================================
Write-Step "Querying available Windows editions..."

$wimFile = Join-Path $isoContentDir "sources\install.wim"
$wimInfo = dism /Get-WimInfo /WimFile:$wimFile

Write-Host "`n$wimInfo" -ForegroundColor Gray

# Parse the WIM info to get indices
$indices = @()
$wimInfo -split "`n" | ForEach-Object {
    if ($_ -match "^Index\s*:\s*(\d+)") {
        $indices += $matches[1]
    }
}

Write-Host "`n" -NoNewline
Write-Host "┌─────────────────────────────────────────────────────────────┐" -ForegroundColor Yellow
Write-Host "│  Which edition index do you want to inject drivers into?   │" -ForegroundColor Yellow
Write-Host "│  (Look for 'Pro Education' or 'Education' above)           │" -ForegroundColor Yellow
Write-Host "└─────────────────────────────────────────────────────────────┘" -ForegroundColor Yellow

do {
    $selectedIndex = Read-Host "Enter index number (available: $($indices -join ', '))"
} while ($selectedIndex -notin $indices)

Write-Success "Selected index: $selectedIndex"

# ============================================================================
# STEP 4: Inject drivers into install.wim
# ============================================================================
Write-Step "Injecting drivers into install.wim (Index $selectedIndex)..."
Write-Info "Mounting image..."

try {
    dism /Mount-Image /ImageFile:$wimFile /Index:$selectedIndex /MountDir:$mountDir
    if ($LASTEXITCODE -ne 0) { throw "Failed to mount install.wim" }
    
    Write-Info "Adding drivers..."
    dism /Image:$mountDir /Add-Driver /Driver:$driverDir /Recurse
    if ($LASTEXITCODE -ne 0) { 
        Write-Info "Some drivers may have failed - this is often normal for incompatible drivers"
    }
    
    Write-Info "Committing changes..."
    dism /Unmount-Image /MountDir:$mountDir /Commit
    if ($LASTEXITCODE -ne 0) { throw "Failed to unmount install.wim" }
    
    Write-Success "Drivers injected into install.wim"
}
catch {
    Write-Err $_.Exception.Message
    Cleanup-Mount $mountDir
    exit 1
}

# ============================================================================
# STEP 5: Inject drivers into boot.wim (both indices)
# ============================================================================
$bootWim = Join-Path $isoContentDir "sources\boot.wim"

foreach ($bootIndex in @(1, 2)) {
    Write-Step "Injecting drivers into boot.wim (Index $bootIndex)..."
    
    try {
        Write-Info "Mounting boot image..."
        dism /Mount-Image /ImageFile:$bootWim /Index:$bootIndex /MountDir:$mountDir
        if ($LASTEXITCODE -ne 0) { throw "Failed to mount boot.wim index $bootIndex" }
        
        Write-Info "Adding drivers..."
        dism /Image:$mountDir /Add-Driver /Driver:$driverDir /Recurse
        # Don't fail on driver add errors - some drivers won't apply to WinPE
        
        Write-Info "Committing changes..."
        dism /Unmount-Image /MountDir:$mountDir /Commit
        if ($LASTEXITCODE -ne 0) { throw "Failed to unmount boot.wim index $bootIndex" }
        
        Write-Success "Drivers injected into boot.wim index $bootIndex"
    }
    catch {
        Write-Err $_.Exception.Message
        Cleanup-Mount $mountDir
        exit 1
    }
}

# ============================================================================
# STEP 6: Rebuild ISO
# ============================================================================
Write-Step "Rebuilding ISO with oscdimg..."
Write-Info "Output: $OutputIso"

$bootFile = Join-Path $isoContentDir "boot\etfsboot.com"
$efiFile = Join-Path $isoContentDir "efi\microsoft\boot\efisys.bin"

# Build the oscdimg command
# Paths need to be quoted in case they contain spaces
$bootData = '2#p0,e,b"{0}"#pEF,e,b"{1}"' -f $bootFile, $efiFile
$argList = '-m -o -u2 -udfver102 -bootdata:{0} "{1}" "{2}"' -f $bootData, $isoContentDir, $OutputIso

Write-Info "Running oscdimg..."
$proc = Start-Process -FilePath $oscdimgPath -ArgumentList $argList -Wait -NoNewWindow -PassThru

if ($proc.ExitCode -ne 0) {
    Write-Err "Failed to create ISO"
    exit 1
}

Write-Success "ISO created successfully!"

# ============================================================================
# CLEANUP
# ============================================================================
Write-Step "Cleaning up..."

$cleanup = Read-Host "Delete working directory ($WorkDir)? [Y/n]"
if ($cleanup -ne 'n' -and $cleanup -ne 'N') {
    Remove-Item -Path $WorkDir -Recurse -Force
    Write-Success "Working directory removed"
} else {
    Write-Info "Working directory preserved at: $WorkDir"
}

# ============================================================================
# DONE
# ============================================================================
Write-Host "`n" -NoNewline
Write-Host "╔══════════════════════════════════════════════════════════════╗" -ForegroundColor Green
Write-Host "║                        COMPLETE!                             ║" -ForegroundColor Green
Write-Host "╚══════════════════════════════════════════════════════════════╝" -ForegroundColor Green
Write-Host "`n    Your driver-injected ISO is ready at:" -ForegroundColor White
Write-Host "    $OutputIso" -ForegroundColor Cyan
Write-Host "`n    Next steps:" -ForegroundColor White
Write-Host "    1. Open Rufus" -ForegroundColor Gray
Write-Host "    2. Select the ISO above" -ForegroundColor Gray
Write-Host "    3. Configure options (remove HW requirements if needed)" -ForegroundColor Gray
Write-Host "    4. Flash to your USB drive" -ForegroundColor Gray
Write-Host ""
