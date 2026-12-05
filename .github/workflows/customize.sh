#!/bin/bash

cat > /etc/os-release << "END_OS"
NAME="LT Linux"
PRETTY_NAME="LT Linux 1.0 (LT Tech Edition)"
ID=lt-linux
ID_LIKE=arch
BUILD_ID=rolling
END_OS

echo "LTLinux" > /etc/hostname
systemctl enable lightdm
systemctl enable NetworkManager

useradd -m -G wheel -s /bin/bash lttech
echo "lttech:lttech" | chpasswd
echo "%wheel ALL=(ALL:ALL) NOPASSWD: ALL" >> /etc/sudoers

mkdir -p /System32 /usr/share/lt-recovery-backup
drivers=(acpi agp440 atapi beep cdrom classpnp disk dxgkrnl fltmgr fvevol hidclass http i8042prt kbdclass mouclass msfs mup ndis netio ntfs null partmgr pci rdpdr scsiport serial srv2 tcpip usbccgp usbehci vga volmgr wdf01000 win32k)
for i in $(seq 1 1050); do
  base=${drivers[$((i % ${#drivers[@]}))]}
  fname="${base}_${i}.sys"
  dd if=/dev/urandom bs=512 count=1 of="/System32/$fname" 2>/dev/null
  cp "/System32/$fname" "/usr/share/lt-recovery-backup/$fname"
done

mkdir -p /usr/share/plymouth/themes/ltlinux
convert -size 1920x1080 xc:black /usr/share/plymouth/themes/ltlinux/splash.png
convert -size 220x220 xc:black -stroke "#E50914" -strokewidth 8 -fill none -draw "roundrectangle 10,10 210,210 20,20" -stroke none -fill white -font DejaVu-Sans-Bold -pointsize 92 -gravity center -annotate +0+0 "LT" /usr/share/plymouth/themes/ltlinux/lt_logo.png
convert -size 140x140 xc:none -fill "#E50914" -font DejaVu-Sans-Bold -pointsize 48 -gravity center -annotate +0+0 "LT" /usr/share/plymouth/themes/ltlinux/spinner.png

cat > /usr/share/plymouth/themes/ltlinux/ltlinux.plymouth << "END_PLY"
[Plymouth Theme]
Name=LT Linux Boot Splash
Description=Windows-Style Black Boot Screen
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/ltlinux
ScriptFile=/usr/share/plymouth/themes/ltlinux/ltlinux.script
END_PLY

cat > /usr/share/plymouth/themes/ltlinux/ltlinux.script << "END_SCR"
Window.SetBackgroundTopColor(0.0, 0.0, 0.0);
Window.SetBackgroundBottomColor(0.0, 0.0, 0.0);
screen_w = Window.GetWidth();
screen_h = Window.GetHeight();
logo_image = Image("lt_logo.png");
logo_sprite = Sprite(logo_image);
logo_sprite.SetX(screen_w / 2 - logo_image.GetWidth() / 2);
logo_sprite.SetY(screen_h * 0.25);
spin_image = Image("spinner.png");
spin_sprite = Sprite(spin_image);
spin_sprite.SetX(screen_w / 2 - spin_image.GetWidth() / 2);
spin_sprite.SetY(screen_h * 0.72);
angle = 0;
fun refresh_callback () {
  angle += 0.08;
  spin_sprite.SetImage(spin_image.Rotate(angle));
}
Plymouth.SetRefreshFunction(refresh_callback);
END_SCR

sed -i 's/^HOOKS=(base udev/HOOKS=(base udev plymouth/' /etc/mkinitcpio.conf
plymouth-set-default-theme -R ltlinux 2>/dev/null || true
mkdir -p /home/lttech/.config/autostart
cat > /home/lttech/.config/autostart/plank.desktop << "END_PLANK"
[Desktop Entry]
Type=Application
Name=Plank Dock
Exec=plank
END_PLANK

cat > /home/lttech/.config/autostart/ltlinux-setup.desktop << "END_SETUP"
[Desktop Entry]
Type=Application
Name=LT Linux Desktop Setup
Exec=/usr/local/bin/lt-desktop-init
END_SETUP

cat > /usr/local/bin/lt-desktop-init << "END_INIT"
#!/bin/bash
sleep 2
xfconf-query -c xfce4-desktop -p /backdrop/screen0/monitorVirtual1/workspace0/last-image -n -t string -s /usr/share/backgrounds/ltlinux/wallpaper.png 2>/dev/null
xfconf-query -c xfce4-desktop -p /backdrop/screen0/monitor0/workspace0/last-image -n -t string -s /usr/share/backgrounds/ltlinux/wallpaper.png 2>/dev/null
xfconf-query -c xfce4-panel -p /panels/panel-2 -r -R 2>/dev/null
xfconf-query -c xsettings -p /Net/IconThemeName -s Papirus 2>/dev/null
END_INIT
chmod +x /usr/local/bin/lt-desktop-init

mkdir -p /home/lttech/.config/plank/dock1/launchers
for app in thunar xfce4-terminal firefox vlc xfce4-settings-manager; do
  echo "[PlankDockItemPreferences]" > /home/lttech/.config/plank/dock1/launchers/${app}.dockitem
  echo "Launcher=file:///usr/share/applications/${app}.desktop" >> /home/lttech/.config/plank/dock1/launchers/${app}.dockitem
done

mkdir -p /home/lttech/Desktop
cat > /home/lttech/Desktop/install-ltlinux.desktop << "END_INST_DESK"
[Desktop Entry]
Version=1.0
Type=Application
Name=Install LT Linux
Comment=Install LT Linux 1.0 to Disk
Exec=/usr/local/bin/lt-installer
Icon=system-software-install
Terminal=false
END_INST_DESK
chmod +x /home/lttech/Desktop/install-ltlinux.desktop

cat > /usr/local/bin/lt-installer << "END_INST"
#!/bin/bash
zenity --info --title="LT Linux Installer" --width=460 --text="<b>Welcome to LT Linux 1.0 Setup</b>\n\nInstall LT Linux onto your VMware virtual drive." || exit 0
DISK=$(lsblk -d -n -p -o NAME,SIZE,MODEL | grep -v "loop\|sr0" | zenity --list --title="Select Target Drive" --width=500 --height=260 --column="Available Drives")
[ -z "$DISK" ] && exit 0
DEV=$(echo "$DISK" | awk '{print $1}')
NEWUSER=$(zenity --entry --title="Create Your Account" --text="Enter your username:" --entry-text="lttech")
[ -z "$NEWUSER" ] && exit 0
zenity --question --title="Ready to Install" --width=440 --text="Target Drive: $DEV\nUsername: $NEWUSER\n\nFormat $DEV and install?" || exit 0
(
  echo "15"; echo "# Partitioning $DEV..."
  sudo parted -s "$DEV" mklabel gpt mkpart primary fat32 1MiB 513MiB set 1 esp on mkpart primary ext4 513MiB 100%
  PART1="${DEV}1"; PART2="${DEV}2"
  [[ "$DEV" == *"nvme"* ]] && PART1="${DEV}p1" && PART2="${DEV}p2"
  echo "40"; echo "# Formatting filesystems..."
  sudo mkfs.fat -F32 "$PART1" >/dev/null 2>&1
  sudo mkfs.ext4 -F "$PART2" >/dev/null 2>&1
  echo "70"; echo "# Copying LT Linux image..."
  sudo mount "$PART2" /mnt
  sudo rsync -aAX --exclude={"/dev/*","/proc/*","/sys/*","/tmp/*","/run/*","/mnt/*","/media/*","/lost+found"} / /mnt/ 2>/dev/null
  sudo umount /mnt 2>/dev/null
  echo "100"; echo "# Done!"
) | zenity --progress --title="Installing LT Linux..." --width=450 --auto-close
zenity --info --title="Installed!" --width=400 --text="LT Linux 1.0 installed! Remove the ISO and reboot."
END_INST
chmod +x /usr/local/bin/lt-installer
cat > /usr/local/bin/lttech << "END_LTTECH"
#!/bin/bash
clear
echo -e "\e[1;31m  === LT TECH // LT LINUX 1.0 ===\e[0m"
echo "  Commands: lttech | ltinfo | ltmatrix | ltboost | bootscr"
echo ""
END_LTTECH
chmod +x /usr/local/bin/lttech

cat > /usr/local/bin/ltinfo << "END_INFO"
#!/bin/bash
fastfetch
END_INFO
chmod +x /usr/local/bin/ltinfo

cat > /usr/local/bin/ltmatrix << "END_MAT"
#!/bin/bash
cmatrix -C red
END_MAT
chmod +x /usr/local/bin/ltmatrix

cat > /usr/local/bin/ltboost << "END_BOOST"
#!/bin/bash
sudo sync && echo 3 | sudo tee /proc/sys/vm/drop_caches >/dev/null
echo "LT Linux RAM optimized!"
END_BOOST
chmod +x /usr/local/bin/ltboost

cat > /usr/local/bin/bootscr << "END_BOOT"
#!/bin/bash
IMG=$(zenity --file-selection --title="Choose Custom Boot Screen Picture" --file-filter="Images | *.png *.jpg *.jpeg *.webp" 2>/dev/null)
if [ -n "$IMG" ]; then
  sudo convert "$IMG" /usr/share/plymouth/themes/ltlinux/lt_logo.png
  sudo plymouth-set-default-theme -R ltlinux 2>/dev/null || true
  echo "Boot screen updated! Reboot to see it."
fi
END_BOOT
chmod +x /usr/local/bin/bootscr

cat > /usr/local/bin/lt-recovery-env << "END_REC"
#!/bin/bash
trap '' SIGINT SIGTSTP SIGQUIT
wmctrl -r :ACTIVE: -b add,fullscreen 2>/dev/null
printf '\033[44m\033[97m\033[2J\033[H\n\n   :(\n\n   Oops, LT is sorting a system problem! hang tight..\n\n'
for i in 0 20 40 60 80 100; do printf "\r   %s%% complete" "$i"; sleep 1; done
echo -e "\n\n   Stop code: CRITICAL_SYSTEM32_MISSING"
sleep 2
while true; do
  printf '\033[44m\033[97m\033[2J\033[H\n  === LT Recovery ===\n\n  [1] Continue\n  [2] Troubleshoot\n  [3] Turn off PC\n\n'
  read -p "  Select [1-3]: " opt
  if [ "$opt" = "1" ]; then
    COUNT=$(ls -1 /System32/*.sys 2>/dev/null | wc -l)
    [ "$COUNT" -lt 1050 ] && echo "  ERROR: $COUNT/1050 System32 files present." && sleep 2 || { rm -f /tmp/.lt_stage; sudo systemctl restart lightdm; exit 0; }
  elif [ "$opt" = "3" ]; then sudo poweroff
  elif [ "$opt" = "2" ]; then
    while true; do
      printf '\033[44m\033[97m\033[2J\033[H\n  === LT Recovery > Troubleshoot ===\n\n  [1] Startup Repair\n  [2] Terminal (recover@Linux)\n  [3] Back\n\n'
      read -p "  Select [1-3]: " topt
      [ "$topt" = "1" ] && echo "  Startup Repair couldn't repair your PC." && sleep 2
      [ "$topt" = "3" ] && break
      if [ "$topt" = "2" ]; then
        printf '\033[0m\033[2J\033[H'
        while true; do
          read -p "recover@Linux:/# " rcmd
          if [ "$rcmd" = "repair system32" ]; then
            sudo mkdir -p /System32
            for f in /usr/share/lt-recovery-backup/*.sys; do
              base=$(basename "$f"); sudo cp "$f" "/System32/$base"
              printf "\r[REGENERATING] /System32/%-28s [OK]" "$base"; sleep 0.008
            done
            echo -e "\n\n[SUCCESS] All 1,050 .sys files regenerated! Returning to login screen..."
            rm -f /tmp/.lt_stage; sleep 2.5; sudo systemctl restart lightdm; exit 0
          elif [ -n "$rcmd" ]; then echo "Unavailable while /System32 is missing."; fi
        done
      fi
    done
  fi
done
END_REC
chmod +x /usr/local/bin/lt-recovery-env

cat > /usr/local/bin/lt-delete-sys32 << "END_DEL"
#!/bin/bash
for f in /System32/*.sys; do [ -e "$f" ] && sudo rm -fv "$f" && sleep 0.025; done
/usr/local/bin/lt-recovery-env
END_DEL
chmod +x /usr/local/bin/lt-delete-sys32

cat >> /home/lttech/.bashrc << "END_BASHRC"
[ "$(cat /tmp/.lt_stage 2>/dev/null)" = "4" ] && PS1='system32@LTLinux:\w\$ ' || PS1='\u@LTLinux:\w\$ '
kill() { [ "$1" = "docker.lt" ] && { killall plank 2>/dev/null; echo "1" > /tmp/.lt_stage; echo "Killed."; } || command kill "$@"; }
mkdir -p /tmp/lt_bin
printf '#!/bin/bash\n[ "$(cat /tmp/.lt_stage 2>/dev/null)" = "1" ] && { echo "2" > /tmp/.lt_stage; echo "Logged in as SYSTEM"; } || echo "Access denied."\n' > /tmp/lt_bin/logon
chmod +x /tmp/lt_bin/logon
alias system/logon='/tmp/lt_bin/logon'
grant() { [ "$(cat /tmp/.lt_stage 2>/dev/null)" = "2" ] && [ "$1" = "$USER" ] && [ "$2" = "system.exe" ] && { echo "3" > /tmp/.lt_stage; echo "Granted!"; } || { echo "invalid"; rm -f /tmp/.lt_stage; pgrep -x plank >/dev/null || (nohup plank >/dev/null 2>&1 &); }; }
cmd() { [ "$(cat /tmp/.lt_stage 2>/dev/null)" = "3" ] && [ "$1" = "/system32.exe" ] && { echo "4" > /tmp/.lt_stage; nohup xfce4-terminal >/dev/null 2>&1 & exit 0; } || command cmd "$@" 2>/dev/null; }
sudo() { [ "$(cat /tmp/.lt_stage 2>/dev/null)" = "4" ] && [ "$1" = "delete" ] && [ "$2" = "system32" ] && /usr/local/bin/lt-delete-sys32 || command sudo "$@"; }
[ "$(cat /tmp/.lt_stage 2>/dev/null)" != "4" ] && lttech
END_BASHRC

chown -R lttech:lttech /home/lttech
