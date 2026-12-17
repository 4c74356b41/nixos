{ config, pkgs, ... }:
{
  # Preserved from Aurora's first-boot /etc/nixos/owner.nix.bak (hostName is
  # set to "mac" in flake.nix; user password remains managed in /etc/shadow).
  aurora.firstboot.passwordHooks = false;

  # Aurora disables sshd at boot unless explicitly opted in.
  aurora.openssh.startAtBoot = true;

  # Suppress kernel errors/warnings from bleeding onto the tuigreet TTY console
  # (still logged normally in dmesg/journalctl).
  boot.consoleLogLevel = 2;

  # apple_soc_edac reports '308200000.event-log source 3' via edac_device_handle_ue()
  # at KERN_EMERG (priority 0), which bypasses consoleLogLevel and keeps printing
  # over tuigreet on boot (1s, 2s, 4s, ...). Nothing depends on this telemetry module.
  boot.blacklistedKernelModules = [ "apple_soc_edac" ];

  # Never suspend/sleep: closing the lid (on battery, AC, or docked) or
  # pressing power/sleep keys performs a graceful system shutdown.
  systemd.services.aurora-m5-sleep-policy.enable = false;
  systemd.targets = {
    sleep.enable = false;
    suspend.enable = false;
    hibernate.enable = false;
    hybrid-sleep.enable = false;
    suspend-then-hibernate.enable = false;
  };
  services.logind.settings.Login = {
    HandleLidSwitch = "poweroff";
    HandleLidSwitchExternalPower = "poweroff";
    HandleLidSwitchDocked = "poweroff";
    HandlePowerKey = "poweroff";
    HandleSuspendKey = "poweroff";
    HandleHibernateKey = "poweroff";
    LidSwitchIgnoreInhibited = "yes";
  };

  # Before greetd / user sessions stop during shutdown (including lid-close
  # poweroff), ask Sway to close GUI windows cleanly so browsers/apps save
  # session state without "didn't shut down properly" banners.
  # Never restart/stop on nixos-rebuild switch, and guard ExecStop on actual
  # system shutdown so rebuilding never kills live Sway workspaces.
  systemd.services.graceful-sway-shutdown = {
    description = "Gracefully close Sway windows before shutdown";
    wantedBy = [ "multi-user.target" ];
    after = [
      "greetd.service"
      "systemd-user-sessions.service"
    ];
    restartIfChanged = false;
    stopIfChanged = false;
    path = [
      pkgs.sway
      pkgs.coreutils
      pkgs.procps
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.coreutils}/bin/true";
      ExecStop = pkgs.writeShellScript "graceful-sway-stop" ''
        state="$(${config.systemd.package}/bin/systemctl is-system-running 2>/dev/null || true)"
        [ "$state" = "stopping" ] || exit 0
        for sock in /run/user/*/sway-ipc.*.sock; do
          [ -S "$sock" ] || continue
          SWAYSOCK="$sock" swaymsg '[app_id=.*] kill; [class=.*] kill' >/dev/null 2>&1 || true
          sleep 1.5
        done
      '';
    };
  };

  # MacBook Pro keyboard ergonomics for PC/Sway muscle memory:
  # - fnmode=2: F1-F12 by default (Alt+F4, Mod4+Shift+F9..F12 work directly);
  #   hold Fn for media/brightness keys.
  # - swap_fn_leftctrl=1 & swap_opt_cmd=1: bottom-left row becomes
  #   [Ctrl] [Fn] [Win/Mod4] [Alt/Mod1] [Space] (standard PC laptop order).
  boot.extraModprobeConfig = ''
    options hid_apple fnmode=2 swap_fn_leftctrl=1 swap_opt_cmd=1
  '';

  # Load apple-admac in initrd so 32a140000/502140000.dma-controller bind and
  # autosuspend (100ms), allowing their DART IOMMUs (32a1c0000/5021c0000.iommu)
  # to reach RPM_SUSPENDED before appledrm's dcp_iboot_wait_audio_dma_idle()
  # checks them during initrd; otherwise both external displays fail -EBUSY.
  boot.initrd.kernelModules = [ "apple-admac" ];

  # Workaround for aurora-silicon/linux#4616 until PR #4624 lands:
  # trigger N1 (apple_centauri) firmware boot via debugfs (1 -> 2 -> 3)
  # before NetworkManager and bluetooth.service start.
  # Safe no-op once the kernel boots the radio automatically.
  systemd.services.aurora-centauri-boot = {
    description = "Boot Apple Centauri (N1) Wi-Fi/Bluetooth firmware";
    wantedBy = [ "multi-user.target" ];
    after = [
      "sys-kernel-debug.mount"
      "systemd-modules-load.service"
      "aurora-vendor-firmware.service"
    ];
    before = [
      "NetworkManager.service"
      "bluetooth.service"
    ];
    wants = [ "sys-kernel-debug.mount" ];
    path = [
      pkgs.kmod
      pkgs.coreutils
      pkgs.util-linux
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      set -eu
      modprobe apple_centauri || true
      mountpoint -q /sys/kernel/debug || mount -t debugfs none /sys/kernel/debug

      for _ in 1 2 3 4 5 6 7 8 9 10; do
        for d in /sys/kernel/debug/apple_centauri/*; do
          [ -r "$d/status" ] && [ -w "$d/rom_boot" ] && break 2
        done
        sleep 1
      done

      booted=0
      for d in /sys/kernel/debug/apple_centauri/*; do
        [ -r "$d/status" ] && [ -w "$d/rom_boot" ] || continue
        state="$(cat "$d/status")"
        printf 'aurora-centauri-boot: %s: %s\n' "$d" "$(printf '%s' "$state" | tr '\n' ' ')"
        # Only primary PCI function (106b:1900, 0000:01:00.0) supports rom_boot;
        # secondary function (106b:1902, 0000:01:00.1) stays firmware_boot=not-started
        # and returns -ENODEV if written to.
        case "$state" in
          *device=1900*) ;;
          *)
            printf 'aurora-centauri-boot: skipping non-primary function %s\n' "$d"
            continue
            ;;
        esac
        case "$state" in
          *firmware_boot=not-started*)
            printf 'aurora-centauri-boot: triggering rom_boot 1 -> 2 -> 3 on %s\n' "$d"
            printf '1\n' > "$d/rom_boot"
            printf '2\n' > "$d/rom_boot"
            printf '3\n' > "$d/rom_boot"
            booted=1
            printf 'aurora-centauri-boot: post-boot %s: %s\n' "$d" "$(cat "$d/status" | tr '\n' ' ')"
            ;;
          *)
            printf 'aurora-centauri-boot: %s already booted, skipping\n' "$d"
            ;;
        esac
      done

      # Wait briefly for Wi-Fi and Bluetooth sysfs nodes to enumerate so
      # NetworkManager and bluetooth.service (ConditionPathIsDirectory=/sys/class/bluetooth)
      # see the hardware immediately on boot.
      if [ "$booted" -eq 1 ]; then
        for _ in $(seq 1 20); do
          has_wifi=0
          has_bt=0
          for _w in /sys/class/net/wl*; do [ -e "$_w" ] && has_wifi=1 && break; done
          for _b in /sys/class/bluetooth/hci*; do [ -e "$_b" ] && has_bt=1 && break; done
          [ "$has_wifi" -eq 1 ] && [ "$has_bt" -eq 1 ] && break
          sleep 0.5
        done
      fi
    '';
  };
}
