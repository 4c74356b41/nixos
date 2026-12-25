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
      # Backport PipeWire 1.6.12 bluez5 fixes (error_count reset, async node
      # removal race with WirePlumber 0.5.17+, unique device/transport serial)
      # onto aurora-pipewire while keeping all of Aurora's audio/HDMI patches.
      aurora-pipewire = prev.aurora-pipewire.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          ./patches/pipewire/0001-reset-error-count.patch
          ./patches/pipewire/0002-async-remove-node.patch
          ./patches/pipewire/0003-unique-serial.patch
        ];
      });
      # WirePlumber 0.5.21 from nixpkgs-unstable (bluez device tracking &
      # loopback bound-ID fixes).
      inherit (inputs.nixpkgs-unstable.legacyPackages.${prev.stdenv.hostPlatform.system}) wireplumber;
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

    # Boot already requires the LUKS passphrase and greetd auto-starts Sway
    # without a second password prompt, so allow Touch ID immediately after boot.
    sep.requirePasswordAfterBoot = false;
  };

  fileSystems."/boot/efi".options = [
    "fmask=0077"
    "dmask=0077"
  ];

  # Re-arm Touch ID after a password unlock on hyprlock following biometric
  # lockout (mirrors aurora's sep.nix rule for sudo/polkit-1/login).
  security.pam.services.hyprlock.rules.auth =
    let
      inherit (config.security.pam.services.hyprlock.rules.auth) unix;
    in
    {
      unix.control = lib.mkForce "[success=ok new_authtok_reqd=ok default=2]";
      aurora-touchid-rearm = {
        inherit (unix) enable;
        order = unix.order + 1;
        control = "optional";
        modulePath = "${pkgs.aurora-touchid-rearm}/lib/security/pam_aurora_touchid.so";
      };
      aurora-touchid-rearm-done = {
        inherit (unix) enable;
        order = unix.order + 2;
        control = "sufficient";
        modulePath = "${pkgs.pam}/lib/security/pam_permit.so";
      };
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
    # - iso_layout=1: swap <> (next to 1) and `~ (next to Z) so `~ is next to 1.
    extraModprobeConfig = ''
      options hid_apple fnmode=2 swap_fn_leftctrl=1 swap_opt_cmd=1 iso_layout=1
      # Raise Aurora GPU memory limits from 50% (~14.8 GiB) to 85% (~25.2 GiB)
      # so 30B+ local LLMs (Ollama/Vulkan) fit in unified memory with headroom.
      options aurora client_mem_limit_pct=85 mem_limit_pct=85
    '';
  };

  # Apply GPU memory limit immediately on rebuild without waiting for reboot.
  systemd.tmpfiles.rules = [
    "w /sys/class/drm/card0/device/gpu_mem_limit_pct - - - - 85"
  ];

  zramSwap.enable = true;

  services = {
    # Disk is already unlocked via LUKS passphrase at boot, so auto-start Sway
    # once instead of prompting for a second password at tuigreet
    # (default_session still prompts if Sway exits).
    greetd.settings.initial_session = {
      user = "sway";
      command = "sway";
    };

    power-profiles-daemon.enable = true;
    upower.enable = true;

    # Never suspend/sleep: closing the lid (on battery, AC, or docked) or
    # pressing sleep/hibernate keys performs a graceful system shutdown.
    # The power/Touch ID button is rebound to Delete below (holding it ~10s still
    # triggers SMC hardware poweroff in an emergency).
    logind.settings.Login = {
      HandleLidSwitch = "ignore";
      HandleLidSwitchExternalPower = "ignore";
      HandleLidSwitchDocked = "ignore";
      HandlePowerKey = "ignore";
      HandlePowerKeyLongPress = "ignore";
      HandleSuspendKey = "poweroff";
      HandleHibernateKey = "poweroff";
      LidSwitchIgnoreInhibited = "yes";
    };

    # Tell libinput to ignore raw macsmc-input events so Sway only sees the
    # translated KEY_DELETE from the virtual keyboard below, while logind
    # (HandleLidSwitch) and fprintd keep direct access to SW_LID / Touch ID.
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

  home-manager.users.sway =
    let
      ollama = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.ollama-vulkan;
    in
    {
      services.polkit-gnome.enable = true;
      home = {
        packages = [
          pkgs.brightnessctl
          ollama
        ];
        pointerCursor = {
          enable = true;
          package = pkgs.adwaita-icon-theme;
          name = "Adwaita";
          size = 24;
          sway.enable = true;
          gtk.enable = true;
          x11.enable = true;
        };
      };
      systemd.user.services.ollama = {
        Unit = {
          Description = "Ollama local LLM server";
          After = [ "network-online.target" ];
        };
        Service = {
          ExecStart = "${ollama}/bin/ollama serve";
          Nice = 19;
          IOSchedulingClass = "idle";
          Environment = [
            "OLLAMA_VULKAN=1"
            "VK_ICD_FILENAMES=/run/opengl-driver/share/vulkan/icd.d/aurora_icd.aarch64.json"
            "OLLAMA_GPU_OVERHEAD=2147483648"
            "OLLAMA_CONTEXT_LENGTH=65536"
            "OLLAMA_FLASH_ATTENTION=1"
            "OLLAMA_KV_CACHE_TYPE=q8_0"
          ];
          Restart = "on-failure";
          RestartSec = 3;
        };
        Install.WantedBy = [ "default.target" ];
      };
    };
}
