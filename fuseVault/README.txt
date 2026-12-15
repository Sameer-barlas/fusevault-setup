FuseVault — Protected Linux Folder & Explorer
===============================================

Target System: Kali Linux 64-bit (Xfce desktop)
Offline USB Installation:

1. Copy both files from the USB drive (or open the USB folder in a terminal):
   - FuseVault-Setup.run
   - README.txt

2. Run the installer as your normal user (NOT with sudo bash):
     bash FuseVault-Setup.run

   The installer will:
   - Check Kali release, 64-bit architecture, /dev/fuse, desktop, and disk space.
   - Simulate package changes first and abort if anything would be removed or downgraded.
   - Ask for your sudo password ONLY to install the FuseVault .deb package (and any bundled offline dependencies).
   - Create ~/FuseFS and ~/.local/share/fusefs, enable the systemd user service, add the menu & FuseVault desktop icon, run a quick self-test, and open FuseVault.

3. Re-running `bash FuseVault-Setup.run` upgrades safely without touching your files.

4. To uninstall while keeping your data:
     ~/.local/share/fusefs/uninstall.sh   (or installer/uninstall.sh)
   Optional export to a normal folder:
     uninstall.sh --export ~/FuseVault-Export

   Your files in ~/.local/share/fusefs and ~/FuseFS are ALWAYS kept on uninstall.
