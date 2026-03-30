### Windows Install Disk with HP Manageability Driver Packs

1. Build one Windows install disk.
2. Create a `drivers` folder on the disk.
3. Add one subfolder per model inside `drivers`.
4. Put the installer script in the root `drivers` folder.
5. After Windows first boot, run the script and pass the model folder name.

## Adult Ed Current Models:

- HP ProBook 640 G5
- HP ProBook 440 G9
- HP EliteBook 660 G11

## Hardware Check
We've found genuine hardware errors on at least one of these machines. They will pass CPU tests and RAM tests, but when combined, they crash reliably.
Here's how to test:
- flash SystemRescue to a 2gb or more USB drive https://www.system-rescue.org/
- F9 boot to usb on machine to test.
- Run ```bash -c 'while true; do date; sleep 1; done' &
stress-ng --cpu 0 --vm 2 --vm-bytes 70% --io 2 --timeout 600 ```
That will run a cpu/ram stress test on all cores for 10 minutes and show a timer.
-If that passes the issue is likely with the drivers/image. If it fails, make a warranty claim on the hardware.


## Prerequisites

- Rufus: https://github.com/pbatard/rufus
- HP Manageability Driver Packs
- - 440 G9 Win 25h2 https://ftp.hp.com/pub/softpaq/sp155001-155500/sp155186.exe
-  - 660 G11 Win 25h2 https://ftp.hp.com/pub/softpaq/sp170001-170500/sp170165.exe
-  - 640 G5 Win10 21h1 https://ftp.hp.com/pub/softpaq/sp114001-114500/sp114135.exe 

**You may want to try out - HP Image Assistant (HPIA): https://ftp.ext.hp.com/pub/caps-softpaq/cmit/HPIA.html**

## Build the Base Install Disk

1. Download the Windows ISO.
2. Flash it to USB using Rufus.

## Prepare Model Driver Packs

Brows to the newly created install disk. You should see the installer and related files.
- Create a new folder `drivers`
- Inside the `drivers` folder, create subfolders for each model
- - 640g5
- - 440g9
- - 660g11 
For each supported model:

1. Extract each driver pack into that model's respective folder.
2. Verify the extracted tree contains `.inf` files.
3. Repeat for each supported model folder.

The installer script recursively installs all `.inf` files it finds under the selected model's folder.

## First-Boot Installation Process (Technician)

After Windows setup completes and you reach desktop:

1. Open an elevated PowerShell window (Run as Administrator).
2. Run the script from the USB and pass the model folder name:

```powershell
powershell -ExecutionPolicy Bypass -File "E:\drivers\Install-HPDriverPack.ps1" 440g9
```

If you are already in the `drivers` folder:

```powershell
.\Install-HPDriverPack.ps1 440g9
```

3. Wait for completion summary.
4. Reboot when the run completes.

The script writes:
- a transcript log
- a CSV per-INF result log

Both logs are saved in the `drivers` folder with a timestamp in the filename.

## Script Usage

The script only needs one argument: the model folder name.

```powershell
powershell -ExecutionPolicy Bypass -File "D:\drivers\Install-HPDriverPack.ps1" 440g9
```

## Validation Checklist

- USB boots and installs Windows normally.
- `drivers\640g5`, `drivers\440g9`, and `drivers\660g11` folders are present.
- Installer script can run as admin from USB.
- Correct model folder can be passed to the script.
- Script logs are created in the `drivers` folder.
- Device state is stable after install and reboot (Wi-Fi, touchpad/input, chipset-class devices).

## Current and Legacy Scripts

- `scripts/Install-HPDriverPack.ps1`: current first-boot installer workflow.
- `scripts/Install-HPSoftPaqs.ps1`: previous SoftPaq workflow retained for reference.

