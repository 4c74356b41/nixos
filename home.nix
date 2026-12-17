{
  config,
  lib,
  pkgs,
  pkgsUnstable,
  isLaptop,
  antigravity-nix,
  openclawPackage,
  openclawGroqPlugin,
  ...
}:
let
  openclawStateDir = "${config.home.homeDirectory}/.openclaw";
  openclaw = pkgs.writeShellScriptBin "openclaw" ''
    export OPENCLAW_NIX_MODE="''${OPENCLAW_NIX_MODE:-0}"
    # The Claude ACP adapter bundles a generic-linux `claude` binary that NixOS can't run.
    export CLAUDE_CODE_EXECUTABLE="${lib.getExe pkgsUnstable.claude-code}"
    export PATH="${
      lib.makeBinPath [
        pkgsUnstable.codex
        pkgsUnstable.claude-code
      ]
    }''${PATH:+:$PATH}"
    exec ${lib.getExe' openclawPackage "openclaw"} "$@"
  '';
  openclawConfigPython = pkgs.python3.withPackages (pythonPackages: [ pythonPackages.json5 ]);
  openclawConfig = pkgs.writeText "openclaw-managed.json" (
    builtins.toJSON {
      gateway = {
        mode = "local";
        bind = "loopback";
        auth.mode = "token";
      };
      # OpenRouter: free models only (`openrouter/free` routes to free models only).
      agents.defaults =
        let
          freeModels = [
            "openrouter/openrouter/free"
            "openrouter/google/gemma-4-31b-it:free"
            "openrouter/google/gemma-4-26b-a4b-it:free"
            "openrouter/nvidia/nemotron-3-ultra-550b-a55b:free"
          ];
        in
        {
          # Cheap front-end: decodes (voice) requests and dispatches real work to Codex/Claude via ACP.
          model = {
            primary = "google/gemini-3.5-flash-lite";
            fallbacks = [
              "openrouter/openrouter/free"
              "openrouter/google/gemma-4-31b-it:free"
            ];
          };
          utilityModel = "google/gemini-3.5-flash-lite";
          # No native (Gemini) sub-agents: every spawn must target codex/claude, i.e. go to ACP.
          subagents = {
            requireAgentId = true;
            allowAgents = [
              "codex"
              "claude"
            ];
            maxChildrenPerAgent = 2;
            # Default reasoning effort for Codex/Claude hand-offs (models are set in AGENTS.md).
            thinking = "medium";
          };
          modelPolicy.allow = freeModels ++ [
            "anthropic/*"
            "google/gemini-3.5-flash-lite"
            "openai/gpt-6-astra"
          ];
          models = lib.genAttrs freeModels (_: { }) // {
            "anthropic/*".agentRuntime.id = "claude-cli";
            "google/gemini-3.5-flash-lite" = { };
            "openai/gpt-6-astra".agentRuntime.id = "codex";
          };
        };
      models.providers.groq = {
        baseUrl = "https://api.groq.com/openai/v1";
        api = "openai-completions";
        apiKey = {
          source = "env";
          provider = "default";
          id = "GROQ_API_KEY";
        };
        models = [
          {
            id = "openai/gpt-oss-20b";
            name = "GPT-OSS 20B (Groq)";
            reasoning = true;
            input = [ "text" ];
            contextWindow = 131072;
            maxTokens = 4096;
          }
        ];
      };
      plugins = {
        load.paths = [ "${openclawGroqPlugin}" ];
        entries = {
          codex.enabled = true;
          groq.enabled = true;
          telegram.enabled = true;
          # Headless ACP sessions can't show permission prompts, so the harness
          # must auto-approve. Only the owner (Telegram pairing) can trigger them.
          acpx = {
            enabled = true;
            config = {
              permissionMode = "approve-all";
              nonInteractivePermissions = "fail";
            };
          };
        };
      };
      acp = {
        enabled = true;
        backend = "acpx";
        allowedAgents = [
          "codex"
          "claude"
        ];
        defaultAgent = "codex";
      };
      channels.telegram = {
        enabled = true;
        tokenFile = "${openclawStateDir}/telegram-token";
        dmPolicy = "pairing";
        groupPolicy = "disabled";
      };
      tools = {
        profile = "minimal";
        # Only extra tool the front-end needs: hand work off to Codex/Claude.
        # sessions_spawn hands work to Codex/Claude. OpenClaw only allows runtime="acp"
        # when the requester itself holds these file/exec tools (no privilege escalation);
        # AGENTS.md tells the front-end not to use them directly.
        alsoAllow = [
          "sessions_spawn"
          "read"
          "write"
          "edit"
          "apply_patch"
          "exec"
          "process"
        ];
        # Code Mode (tools via generated JS) kept failing with Gemini; call tools directly.
        codeMode.enabled = false;
        # Small tool set: expose sessions_spawn directly. Behind Tool Search, Flash-Lite
        # sometimes searched for it, never called it, and claimed the task was sent.
        toolSearch = false;
        # Voice messages: Groq Whisper only (free tier), no paid fallback.
        media = {
          models = [
            {
              provider = "groq";
              model = "whisper-large-v3-turbo";
              capabilities = [ "audio" ];
            }
          ];
          audio = {
            enabled = true;
            # Post the raw transcript to the chat before the agent runs, so forwarded
            # voice notes double as speech-to-text (AGENTS.md: forwarded => NO_REPLY).
            echoTranscript = true;
            echoFormat = "📝 {transcript}";
          };
        };
      };
    }
  );
  initializeOpenclaw = pkgs.writeShellScript "initialize-openclaw" ''
    set -eu
    cd ${lib.escapeShellArg openclawStateDir}
    umask 077

    if [ ! -f .env ] || ! ${pkgs.gnugrep}/bin/grep -q '^OPENCLAW_GATEWAY_TOKEN=.' .env; then
      tmp=$(${pkgs.coreutils}/bin/mktemp .env.XXXXXXXX)
      trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
      {
        if [ -f .env ]; then
          ${pkgs.coreutils}/bin/cat .env
          printf '\n'
        fi
        printf 'OPENCLAW_GATEWAY_TOKEN='
        ${lib.getExe pkgs.openssl} rand -hex 32
      } > "$tmp"
      ${pkgs.coreutils}/bin/mv -fT -- "$tmp" .env
    fi

    ${lib.getExe' openclawConfigPython "python3"} - ${openclawConfig} <<'PY'
    import json
    import os
    from pathlib import Path
    import sys
    from tempfile import NamedTemporaryFile

    import json5


    def merge(existing, managed):
        result = dict(existing) if isinstance(existing, dict) else {}
        for key, value in managed.items():
            result[key] = merge(result.get(key), value) if isinstance(value, dict) else value
        return result


    def has_groq_key():
        if os.environ.get("GROQ_API_KEY"):
            return True
        value = ""
        for line in Path(".env").read_text().splitlines():
            key, separator, entry = line.partition("=")
            if separator and key.split() in (["GROQ_API_KEY"], ["export", "GROQ_API_KEY"]):
                value = entry.split("#", 1)[0].strip().strip("\"'").strip()
        return bool(value)


    config_path = Path("openclaw.json")
    current = json5.loads(config_path.read_text()) if config_path.exists() else {}
    if not isinstance(current, dict):
        raise ValueError("OpenClaw configuration must contain a JSON5 object")
    managed = json.loads(Path(sys.argv[1]).read_text())
    groq = managed["models"]["providers"].pop("groq")
    groq_model = "groq/" + groq["models"][0]["id"]
    (groq_plugin_path,) = managed["plugins"].pop("load")["paths"]

    # The Nix allowlist replaces the live one. Pairing and other local settings are preserved.
    result = merge(current, managed)
    plugin_load = result["plugins"].get("load", {})
    # Prefer the declared plugin and drop its store paths from earlier generations.
    other_paths = [
        path
        for path in plugin_load.get("paths", [])
        if path != groq_plugin_path and not (
            Path(path).parent == Path("/nix/store")
            and Path(path).name.split("-", 1)[-1].startswith("openclaw-runtime-plugin-groq-")
        )
    ]
    result["plugins"]["load"] = {**plugin_load, "paths": [groq_plugin_path, *other_paths]}

    providers = result["models"]["providers"]
    defaults = result["agents"]["defaults"]
    if has_groq_key():
        providers["groq"] = groq
        defaults["models"].setdefault(groq_model, {})
        defaults["modelPolicy"]["allow"].append(groq_model)
    else:
        providers.pop("groq", None)
        defaults["models"].pop(groq_model, None)

    if result != current:
        with NamedTemporaryFile(mode="w", dir=".", prefix=".openclaw-config.", delete=False) as temporary:
            try:
                json.dump(result, temporary, indent=2)
                temporary.write("\n")
                temporary.close()
                os.replace(temporary.name, config_path)
            finally:
                Path(temporary.name).unlink(missing_ok=True)
    PY
  '';
in
{
  imports = [
    ./home/waybar.nix
    ./home/dotfiles.nix
    ./home/programs.nix
    ./home/sway.nix
    ./home/aerc.nix
  ];

  home = {
    username = "sway";
    homeDirectory = "/home/sway";
    stateVersion = "26.05";
    packages =
      with pkgs;
      [
        # quality of life
        ksnip
        rofi
        grim
        slurp
        wl-clipboard
        copyq

        # nixos
        fastfetch
        btop
        podman-compose

        # files
        (pkgs.thunar.override {
          thunarPlugins = [ pkgs.thunar-archive-plugin ];
        })
        xfconf
        file-roller

        # network
        curl
        bind
        networkmanagerapplet
        networkmanager_dmenu

        # bluetooth
        rofi-bluetooth
        playerctl

        # tools
        nixd
        nixfmt

        python312
        powershell
        git
        gh
        git-credential-keepassxc

        # kubectl
        # kubernetes-helm
        # fluxcd
        # istioctl

        # withImmutableConfig = false: the default (true) strips pip from the
        # Python env and makes ~/.azure read-only, so `az extension add` fails.
        (azure-cli.override { withImmutableConfig = false; })
        kubelogin
        databricks-cli
        terraform
        tflint

        jsonnet
        jq
        yq

        antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
        pkgsUnstable.yt-dlp

        pkgsUnstable.claude-code
        pkgsUnstable.codex
        pkgsUnstable.rtk

        # notes
        obsidian

        # defined in home/programs.nix
        # code
        # keepassxc
        # foot
        # defined in configuration.nix
        # helium
      ]
      ++ lib.optional (openclawPackage != null) openclaw
      ++ (lib.optional isLaptop pkgs.brightnessctl)
      ++ (lib.optionals (!isLaptop) [
        pkgs.android-tools
        pkgs.jdk17
      ]);
  };

  systemd.user.services.openclaw-gateway = lib.mkIf (openclawPackage != null) {
    Unit = {
      Description = "OpenClaw gateway";
      ConditionPathExists = "${openclawStateDir}/telegram-token";
    };
    Service = {
      WorkingDirectory = openclawStateDir;
      ExecStartPre = initializeOpenclaw;
      ExecStart = "${lib.getExe' openclaw "openclaw"} gateway run";
      Restart = "on-failure";
      RestartSec = 5;
      UMask = "0077";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
