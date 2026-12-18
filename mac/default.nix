{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    inputs.aurora.inputs.apple-silicon.nixosModules.default
    inputs.aurora.nixosModules.default
    inputs.aurora.nixosModules.image
    inputs.aurora.nixosModules.installed
    ./machine.nix
  ];

  nixpkgs.overlays = [
    inputs.aurora.inputs.apple-silicon.overlays.default
    inputs.aurora.overlays.default
    (_: prev: {
      # azure-cli depends on python fabric, which is marked broken in
      # Aurora's pinned nixpkgs; take it from our nixpkgs instead.
      inherit (inputs.nixpkgs.legacyPackages.${prev.stdenv.hostPlatform.system}) azure-cli;
      # Aurora's overlay bumps libinput to 1.32.0 (which added
      # LIBINPUT_CONFIG_SCROLL_CIRCULAR), tripping -Werror=switch in
      # sway-unwrapped 1.12's sway/ipc-json.c.
      sway-unwrapped = prev.sway-unwrapped.overrideAttrs (old: {
        mesonFlags = (old.mesonFlags or [ ]) ++ [ "-Dwerror=false" ];
      });
    })
  ];

  aurora = {
    update.flake = "/home/sway/nixos#mac";

    # Speakers unused: no speaker protection daemon or boot-time
    # speaker calibration. The kernel keeps the amps at its safe
    # floor (quiet, not fully silent); headphones/Bluetooth unaffected.
    speakerguardd = {
      v2.enable = lib.mkForce false;
      upgrade.enable = lib.mkForce false;
    };

    # Preserved from Aurora's first-boot /etc/nixos/owner.nix.bak (hostName is
    # set to "mac" in flake.nix; user password remains managed in /etc/shadow).
    firstboot.passwordHooks = false;

    # Aurora disables sshd at boot unless explicitly opted in.
    openssh.startAtBoot = true;

    # Flatpak is disabled on mac in favor of bwrap-sandboxed native apps.
    flatpak.enable = false;
  };

  boot = {
    # Suppress kernel errors/warnings from bleeding onto the tuigreet TTY console
    # (still logged normally in dmesg/journalctl).
    consoleLogLevel = 2;

    # apple_soc_edac reports '308200000.event-log source 3' via edac_device_handle_ue()
    # at KERN_EMERG (priority 0), which bypasses consoleLogLevel and keeps printing
    # over tuigreet on boot (1s, 2s, 4s, ...). Nothing depends on this telemetry module.
    blacklistedKernelModules = [ "apple_soc_edac" ];

    # Load apple-admac in initrd so 32a140000/502140000.dma-controller bind and
    # autosuspend (100ms), allowing their DART IOMMUs (32a1c0000/5021c0000.iommu)
    # to reach RPM_SUSPENDED before appledrm's dcp_iboot_wait_audio_dma_idle()
    # checks them during initrd; otherwise both external displays fail -EBUSY.
    initrd.kernelModules = [ "apple-admac" ];

    # Required by power-button-delete virtual keyboard below.
    kernelModules = [ "uinput" ];

    # MacBook Pro keyboard ergonomics for PC/Sway muscle memory:
    # - fnmode=2: F1-F12 by default (Alt+F4, Mod4+Shift+F9..F12 work directly);
    #   hold Fn for media/brightness keys.
    # - swap_fn_leftctrl=1 & swap_opt_cmd=1: bottom-left row becomes
    #   [Ctrl] [Fn] [Win/Mod4] [Alt/Mod1] [Space] (standard PC laptop order).
    extraModprobeConfig = ''
      options hid_apple fnmode=2 swap_fn_leftctrl=1 swap_opt_cmd=1
    '';
  };

  zramSwap.enable = true;

  services = {
    power-profiles-daemon.enable = true;
    upower.enable = true;

    # Never suspend/sleep: closing the lid (on battery, AC, or docked) or
    # pressing sleep/hibernate keys performs a graceful system shutdown.
    # The power/Touch ID button is rebound to Delete below (holding it ~10s still
    # triggers SMC hardware poweroff in an emergency).
    logind.settings.Login = {
      HandleLidSwitch = "poweroff";
      HandleLidSwitchExternalPower = "poweroff";
      HandleLidSwitchDocked = "poweroff";
      HandlePowerKey = "ignore";
      HandlePowerKeyLongPress = "ignore";
      HandleSuspendKey = "poweroff";
      HandleHibernateKey = "poweroff";
      LidSwitchIgnoreInhibited = "yes";
    };

    # Tell libinput to ignore raw macsmc-input events so Sway only sees the
    # translated KEY_DELETE from the virtual keyboard below, while logind
    # (HandleLidSwitch) and fprintd keep direct access to SW_LID / Touch ID.
    udev.extraRules = ''
      ACTION=="add|change", SUBSYSTEM=="input", KERNEL=="event*", ATTRS{name}=="Apple SMC power/lid events", ENV{LIBINPUT_IGNORE_DEVICE}="1"
    '';
  };

  systemd = {
    targets =
      lib.genAttrs
        [
          "sleep"
          "suspend"
          "hibernate"
          "hybrid-sleep"
          "suspend-then-hibernate"
        ]
        (_: {
          enable = false;
        });

    services = {
      aurora-m5-sleep-policy.enable = false;

      # Before greetd / user sessions stop during shutdown (including lid-close
      # poweroff), ask Sway to close GUI windows cleanly so browsers/apps save
      # session state without "didn't shut down properly" banners.
      # Never restart/stop on nixos-rebuild switch, and guard ExecStop on actual
      # system shutdown so rebuilding never kills live Sway workspaces.
      graceful-sway-shutdown = {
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
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${lib.getExe' pkgs.coreutils "true"}";
          ExecStop = pkgs.writeShellScript "graceful-sway-stop" ''
            state="$(${lib.getExe' config.systemd.package "systemctl"} is-system-running 2>/dev/null || true)"
            [ "$state" = "stopping" ] || exit 0
            for sock in /run/user/*/sway-ipc.*.sock; do
              [ -S "$sock" ] || continue
              SWAYSOCK="$sock" swaymsg '[app_id=.*] kill; [class=.*] kill' >/dev/null 2>&1 || true
              sleep 1.5
            done
          '';
        };
      };

      # Workaround for aurora-silicon/linux#4616 until PR #4624 lands:
      # trigger N1 (apple_centauri) firmware boot via debugfs (1 -> 2 -> 3)
      # before NetworkManager and bluetooth.service start.
      # Safe no-op once the kernel boots the radio automatically.
      aurora-centauri-boot = {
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

      # Rebind the Touch ID / power button click (KEY_POWER on macsmc-input) to
      # KEY_DELETE without grabbing the device so logind and fprintd keep direct
      # access to SW_LID and light capacitive touches still trigger Touch ID.
      power-button-delete = {
        description = "Map Apple SMC power button presses to KEY_DELETE";
        wantedBy = [ "multi-user.target" ];
        before = [ "greetd.service" ];
        serviceConfig = {
          ExecStart = pkgs.writeScript "power-button-delete" ''
            #!${lib.getExe pkgs.python3}
            import fcntl
            import glob
            import os
            import select
            import signal
            import struct
            import time

            DEVICE_NAME = "Apple SMC power/lid events"

            EV_SYN = 0x00
            EV_KEY = 0x01
            SYN_REPORT = 0
            KEY_DELETE = 111
            KEY_POWER = 116
            BUS_VIRTUAL = 0x06

            UI_DEV_CREATE = 0x5501
            UI_DEV_DESTROY = 0x5502
            UI_DEV_SETUP = 0x405C5503
            UI_SET_EVBIT = 0x40045564
            UI_SET_KEYBIT = 0x40045565

            INPUT_EVENT = struct.Struct("=qqHHi")
            UINPUT_SETUP = struct.Struct("=HHHH80sI")


            def handle_signal(_signum, _frame):
                raise SystemExit(0)


            signal.signal(signal.SIGTERM, handle_signal)
            signal.signal(signal.SIGINT, handle_signal)


            def find_power_device():
                for name_path in sorted(glob.glob("/sys/class/input/event*/device/name")):
                    try:
                        with open(name_path, "r", encoding="utf-8", errors="ignore") as f:
                            if f.read().strip() == DEVICE_NAME:
                                event_name = os.path.basename(
                                    os.path.dirname(os.path.dirname(name_path))
                                )
                                return f"/dev/input/{event_name}"
                    except OSError:
                        continue
                return None


            def create_virtual_keyboard():
                ufd = os.open("/dev/uinput", os.O_WRONLY)
                try:
                    fcntl.ioctl(ufd, UI_SET_EVBIT, EV_SYN)
                    fcntl.ioctl(ufd, UI_SET_EVBIT, EV_KEY)
                    # Expose keys 1..57 so udev input_id tags this device as
                    # ID_INPUT_KEYBOARD=1 (ensuring libinput/Sway attach it as a
                    # keyboard), plus KEY_DELETE.
                    for key in range(1, 58):
                        fcntl.ioctl(ufd, UI_SET_KEYBIT, key)
                    fcntl.ioctl(ufd, UI_SET_KEYBIT, KEY_DELETE)
                    setup = UINPUT_SETUP.pack(
                        BUS_VIRTUAL, 0, 0, 1, b"Apple SMC power-as-delete", 0
                    )
                    fcntl.ioctl(ufd, UI_DEV_SETUP, setup)
                    fcntl.ioctl(ufd, UI_DEV_CREATE)
                    return ufd
                except Exception:
                    os.close(ufd)
                    raise


            def emit_key(ufd, code, value):
                os.write(ufd, INPUT_EVENT.pack(0, 0, EV_KEY, code, value))
                os.write(ufd, INPUT_EVENT.pack(0, 0, EV_SYN, SYN_REPORT, 0))


            def main():
                dev_path = None
                while dev_path is None:
                    dev_path = find_power_device()
                    if dev_path is None:
                        time.sleep(0.5)

                while not os.path.exists("/dev/uinput"):
                    time.sleep(0.2)

                src_fd = os.open(dev_path, os.O_RDONLY)
                ufd = create_virtual_keyboard()
                pressed = False
                try:
                    while True:
                        readable, _, _ = select.select([src_fd], [], [], 1.0)
                        if not readable:
                            continue
                        data = os.read(src_fd, INPUT_EVENT.size * 16)
                        if not data:
                            break
                        usable = len(data) - (len(data) % INPUT_EVENT.size)
                        for _sec, _usec, ev_type, code, value in INPUT_EVENT.iter_unpack(
                            data[:usable]
                        ):
                            if ev_type == EV_KEY and code == KEY_POWER and value in (0, 1):
                                emit_key(ufd, KEY_DELETE, value)
                                pressed = bool(value)
                finally:
                    if pressed:
                        try:
                            emit_key(ufd, KEY_DELETE, 0)
                        except OSError:
                            pass
                    try:
                        fcntl.ioctl(ufd, UI_DEV_DESTROY)
                    except OSError:
                        pass
                    os.close(ufd)
                    os.close(src_fd)


            if __name__ == "__main__":
                main()
          '';
          Restart = "on-failure";
          RestartSec = 2;
        };
      };
    };
  };

  # Expose org.keepassxc.KeePassXC.policy in /run/current-system/sw/share/polkit-1/actions
  # so polkitd authorizes KeePassXC Quick Unlock (Touch ID via pam_fprintd).
  environment.systemPackages = [ pkgs.keepassxc ];

  home-manager.users.sway = {
    services.hyprpolkitagent.enable = true;
    home.packages = [ pkgs.brightnessctl ];
  };
}
