### How to Create a JCPS Windows Install Disk (with drivers injected)

This guide builds a Windows install USB and injects the currently-installed drivers from a reference machine into the Windows setup image.

Assumptions:
- You are building a Windows 11 (ex: 25H2) Home/Pro/Education ISO (English US).
- Target edition is **Pro Education** (sometimes referred to as “Education Pro”).
- You have a “reference” machine of the same/similar model as the devices you’ll image.
- You must have at least a 16gb drive for the installer - USB HDD is recommended

Important notes:
- Run commands in **Windows Terminal (Admin)**.
- Start by navigating to your home folder so relative paths work:
  ```powershell
  cd $HOME
  ```

## 1) Get Rufus

- Download Rufus: https://github.com/pbatard/rufus
	- JCPS sometimes blocks functionality you will need.
	- Make sure Rufus can do online updates.
	- You can still write a disk without the extra stuff, but manual downloads/bypass steps may be required.
	- Enable “List USB Hard Drives” if you’re writing to a USB HDD.

## 2) Download Windows

- Download Windows ISO - I'm using 25H2 Home/Pro/Edu in English US

## 3) Prepare the reference machine

- Use a reference machine that matches the target models as closely as possible.
- Run Windows Update until fully current.
- Install any vendor driver packs/tools you normally use (Dell Command Update / Lenovo Vantage / HP Image Assistant), then reboot.

## 4) Export currently-installed drivers (reference machine)

Create a folder and export drivers from the running OS:

PowerShell (recommended):
```powershell
mkdir ExportedDrivers
dism /online /export-driver /destination:ExportedDrivers
```

Result: `ExportedDrivers` folder now contains `.inf` driver folders.

## 5 Copy ISO contents to a working folder

1. Double-click the ISO in your Downloads folder to mount it (Windows assigns a drive letter automatically, e.g. `D:`).
2. Copy everything to a working folder (replace `D:` with your mounted drive letter):

```powershell
xcopy D:\* WinISO /E /H /I
```

3. Right-click the mounted drive in Explorer → **Eject** when done.

## 6 Find the correct image index (Pro Education / Education)

```powershell
dism /Get-WimInfo /WimFile:WinISO\sources\install.wim
```

Look for a “Name” that matches your target edition, typically one of:
- `Windows 11 Education`
- `Windows 11 Pro Education`

Record the **Index** number for the edition you want.

## 7 Mount the images and inject drivers

We inject drivers into **both** `install.wim` (the OS) and `boot.wim` (Windows Setup / PE) so hardware is recognized during install and after first boot.

### 7.1 Inject into install.wim

Replace index with your Pro Education/Education index from step 6:
```powershell
mkdir WinMount
dism /Mount-Image /ImageFile:WinISO\sources\install.wim /Index:6 /MountDir:WinMount
dism /Image:WinMount /Add-Driver /Driver:ExportedDrivers /Recurse
dism /Unmount-Image /MountDir:WinMount /Commit
```
Note: exporting only one index produces a single-edition `install.wim` (often desirable for deployment). If you want to keep all editions, export each index.

### 7.2 Inject into boot.wim

`boot.wim` typically has two indexes (1 = Windows PE, 2 = Windows Setup). Inject into **both**:

```powershell
dism /Mount-Image /ImageFile:WinISO\sources\boot.wim /Index:1 /MountDir:WinMount
dism /Image:WinMount /Add-Driver /Driver:ExportedDrivers /Recurse
dism /Unmount-Image /MountDir:WinMount /Commit

dism /Mount-Image /ImageFile:WinISO\sources\boot.wim /Index:2 /MountDir:WinMount
dism /Image:WinMount /Add-Driver /Driver:ExportedDrivers /Recurse
dism /Unmount-Image /MountDir:WinMount /Commit
```


## 8 Build an updated ISO (so Rufus can flash it)

Rufus flashes from an ISO, so after servicing the files you need to rebuild one.

Install **Windows ADK** (Deployment Tools) if you don't have it:
https://learn.microsoft.com/en-us/windows-hardware/get-started/adk-install

Then run:
```powershell
$src = "WinISO"
$dst = "$HOME\Downloads\Win11_WithDrivers.iso"
$boot = "$src\boot\etfsboot.com"
$efi  = "$src\efi\microsoft\boot\efisys.bin"

oscdimg -m -o -u2 -udfver102 -bootdata:2#p0,e,b"$boot"#pEF,e,b"$efi" $src $dst
```

## 9 Flash and choose Rufus options
- In Rufus, select the updated ISO you created.
- Options to choose are tricky:
	- If you NEED to use old hardware, you can remove hardware requirements.
	- Leave requirement for online MS account.

---

## Automated Script (Optional)

Instead of manually running steps 4-8, you can use the included PowerShell script to automate the entire process.

### Download/Copy the script

Place `Inject-Drivers.ps1` from the `scripts` folder onto your reference machine.

### Unblock the script (required for downloaded files)

Windows blocks scripts downloaded from the internet. Run this to unblock it:

```powershell
Unblock-File -Path .\Inject-Drivers.ps1
```

### Set execution policy (if needed)

If you haven't allowed PowerShell scripts before, temporarily allow them for this session:

```powershell
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process
```

### Run the script

Run as Administrator in Windows Terminal:

```powershell
powershell -ExecutionPolicy Bypass -File .\Inject-Drivers.ps1
```

Or with explicit paths:

```powershell
powershell -ExecutionPolicy Bypass -File .\Inject-Drivers.ps1 -IsoPath "C:\Users\You\Downloads\Win11_25H2.iso" -OutputIso "C:\Users\You\Downloads\Win11_WithDrivers.iso"
```

The script will:
1. Check for Windows ADK (oscdimg)
2. Open a file picker to select your Windows ISO
3. Export drivers from the current machine
4. Show available Windows editions and prompt you to select one
5. Inject drivers into both `install.wim` and `boot.wim`
6. Rebuild the ISO ready for Rufus

