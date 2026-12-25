{
  config,
  isMac,
  lib,
  pkgs,
  ...
}:
let
  pwsh = lib.getExe' pkgs.powershell "pwsh";
  jsonSettings = {
    "editor.autoIndent" = "advanced";
    "editor.insertSpaces" = true;
    "editor.tabSize" = 2;
    "editor.defaultFormatter" = "vscode.json-language-features";
  };
in
{
  # Hide noisy helper/CLI .desktop entries from fuzzel while keeping binaries
  # and MIME handlers intact.
  xdg.dataFile =
    (lib.genAttrs
      [
        "applications/btop.desktop"
        "applications/com.github.hluk.copyq.desktop"
        "applications/foot-server.desktop"
        "applications/footclient.desktop"
        "applications/thunar-bulk-rename.desktop"
        "applications/thunar-settings.desktop"
      ]
      (_: {
        text = ''
          [Desktop Entry]
          Type=Application
          Name=Hidden
          NoDisplay=true
        '';
      })
    )
    // {
      "applications/org.gnome.FileRoller.desktop".text =
        builtins.readFile "${pkgs.file-roller}/share/applications/org.gnome.FileRoller.desktop"
        + "\nNoDisplay=true\n";
    };

  home.file.".vscode/argv.json" = {
    force = true;
    text = builtins.toJSON {
      enable-crash-reporter = true;
      crash-reporter-id = "ba34b5a2-e4b5-498f-b124-c9ffc988aac8";
      password-store = "gnome-libsecret";
    };
  };

  programs = {
    foot = {
      enable = true;
      settings.main.shell = pwsh;
    };
    fuzzel = {
      enable = true;
      settings = {
        main = {
          font = "JetBrainsMono Nerd Font:size=11";
          terminal = lib.getExe pkgs.foot;
          dpi-aware = "yes";
          lines = 10;
          width = 36;
          horizontal-pad = 14;
          vertical-pad = 10;
          inner-pad = 6;
        };
        border = {
          width = 1;
          radius = 8;
        };
        colors = {
          background = "181825e6";
          text = "cdd6f4ff";
          prompt = "a6adc8ff";
          placeholder = "6c7086ff";
          input = "cdd6f4ff";
          match = "89b4faff";
          selection = "313244ff";
          selection-text = "cdd6f4ff";
          selection-match = "89b4faff";
          border = "45475aff";
        };
        key-bindings = {
          prev = "none";
          next = "none";
          prev-with-wrap = "Up Control+p ISO_Left_Tab";
          next-with-wrap = "Down Control+n";
        };
      };
    };
    keepassxc = {
      enable = true;
      settings = {
        Browser = {
          Enabled = true;
          UpdateBinaryPath = false;

          UseCustomBrowser = true;
          CustomBrowserType = 1;
          CustomBrowserLocation = "${config.home.homeDirectory}/.config/net.imput.helium/NativeMessagingHosts";
        };
        GUI = {
          AdvancedSettings = true;
          ApplicationTheme = "dark";
          CompactMode = true;
          HidePasswords = true;
        };
        Security = {
          LockDatabaseIdle = true;
          LockDatabaseIdleSeconds = 7200;
          LockDatabaseMinimize = false;
          LockDatabaseScreenLock = false;

          EnableCopyOnDoubleClick = true;
          QuickUnlock = isMac;
        };
        FdoSecrets = {
          Enabled = true;
          ConfirmAccessItem = false;
        };
        SSHAgent.Enabled = true;
      };
    };
    vscode = {
      enable = true;
      mutableExtensionsDir = false;
      package = pkgs.vscode.overrideAttrs (old: {
        # The bundled Copilot runtime loads OpenSSL dynamically for TLS.
        appendRunpaths = (old.appendRunpaths or [ ]) ++ [ (lib.makeLibraryPath [ pkgs.openssl ]) ];
      });
      profiles.default = {
        keybindings = [
          {
            key = "ctrl+alt+s";
            command = "workbench.action.files.saveWithoutFormatting";
            when = "editorTextFocus";
          }
          {
            key = "alt+shift+f";
            command = "editor.action.formatDocument";
            when = "editorHasDocumentFormattingProvider && editorTextFocus && !editorReadonly && !inCompositeEditor";
          }
          {
            key = "alt+shift+d";
            command = "workbench.files.action.compareFileWith";
            when = "editorFocus";
          }
        ];
        userSettings = {
          # --- UI & Layout ---
          "breadcrumbs.enabled" = false;
          "chat.viewSessions.orientation" = "stacked";
          "editor.minimap.enabled" = false;
          "workbench.panel.opensMaximized" = "never";
          "workbench.sideBar.location" = "right";
          "workbench.startupEditor" = "none";
          "workbench.tree.indent" = 16;

          # --- Editor Behavior & Formatting ---
          "diffEditor.ignoreTrimWhitespace" = true;
          "editor.accessibilitySupport" = "off";
          "editor.formatOnSave" = true;
          "editor.guides.bracketPairs" = "active";
          "editor.inlineSuggest.enabled" = true;
          "editor.renderControlCharacters" = true;
          "editor.renderWhitespace" = "all";
          "editor.unicodeHighlight.invisibleCharacters" = true;
          "editor.unicodeHighlight.nonBasicASCII" = false;
          "json.format.keepLines" = true;

          # --- File Associations ---
          "files.associations" = {
            ".github/workflows/*.yaml" = "jsonc";
            ".github/workflows/*.yml" = "jsonc";
          };

          # --- File & Save Standards ---
          "files.eol" = "\n";
          "files.insertFinalNewline" = true;
          "files.trimFinalNewlines" = true;
          "files.trimTrailingWhitespace" = true;

          # --- Explorer & Search Noise Reduction ---
          "explorer.confirmDelete" = false;
          "explorer.confirmDragAndDrop" = false;
          "explorer.confirmPasteNative" = false;
          "files.exclude" = {
            # OS Noise
            "**/.DS_Store" = true;
            "**/Thumbs.db" = true;
            "**/desktop.ini" = true;
            # Python & Jupyter
            "**/__pycache__" = true;
            "**/.pytest_cache" = true;
            "**/.ipynb_checkpoints" = true;
            "**/*.egg-info" = true;
            "**/*.pyc" = true;
          };

          "search.exclude" = {
            # Environments & Dependencies
            "**/.direnv" = true;
            "**/.venv" = true;
            "**/venv" = true;
            "**/env" = true;
            "**/node_modules" = true;
            # Terraform
            "**/.terraform" = true;
            "**/*.tfstate" = true;
            "**/*.tfstate.backup" = true;
            "**/.terraform.lock.hcl" = true;
            # Build & Cache Directories
            "**/.cache" = true;
            "**/build" = true;
            "**/dist" = true;
            "**/coverage" = true;
            "**/htmlcov" = true;
            # Logs & Binaries
            "**/*.log" = true;
            "**/*.exe" = true;
            "**/*.dll" = true;
            "**/*.so" = true;
          };

          # --- Terminal ---
          "debug.internalConsoleOptions" = "neverOpen";
          "debug.openDebug" = "neverOpen";
          "terminal.integrated.defaultProfile.linux" = "pwsh";
          "terminal.integrated.focusAfterRun" = "none";
          "terminal.integrated.hideOnStartup" = "always";
          "terminal.integrated.scrollback" = 10000;

          # --- Git ---
          "git.openRepositoryInParentFolders" = "never";

          # --- Language Specifics ---
          "[json]" = jsonSettings;
          "[jsonc]" = jsonSettings;
          "[python]" = {
            "editor.formatOnType" = true;
          };
          "[yaml]" = {
            "editor.autoIndent" = "advanced";
            "editor.insertSpaces" = true;
            "editor.tabSize" = 2;
            "editor.defaultFormatter" = "redhat.vscode-yaml";
          };

          # --- PowerShell ---
          "powershell.powerShellAdditionalExePaths".local = pwsh;
          "powershell.codeFormatting.autoCorrectAliases" = true;
          "powershell.codeFormatting.pipelineIndentationStyle" = "IncreaseIndentationForFirstPipeline";
          "powershell.codeFormatting.useCorrectCasing" = true;
          "powershell.integratedConsole.focusConsoleOnExecute" = false;
          "powershell.integratedConsole.showOnStartup" = false;
          "powershell.promptToUpdatePowerShell" = false;

          # --- Vim ---
          "vim.startInInsertMode" = true;
          "vim.useCtrlKeys" = false;

          # --- AI, Chat & Extensions ---
          "azureTerraform.survey" = {
            "surveyPromptDate" = "never";
            "surveyPromptIgnoredCount" = 0;
          };
          "chat.hookFilesLocations" = {
            ".claude/settings.json" = true;
            ".claude/settings.local.json" = true;
            ".github/hooks" = true;
            "~/.agents/hooks" = true;
            "~/.claude/settings.json" = true;
            "~/.copilot/hooks" = true;
          };
          "chat.mcp.serverSampling" = {
            "Azure MCP Server Provider: Azure MCP" = {
              "allowedDuringChat" = true;
            };
          };
          "extensions.ignoreRecommendations" = true;
          "github.copilot.nextEditSuggestions.enabled" = true;
        };

        extensions = with pkgs.vscode-extensions; [
          github.vscode-pull-request-github
          gruntfuggly.todo-tree
          ms-vscode.powershell
          vscodevim.vim
          yzhang.markdown-all-in-one
        ];
      };
    };
  };
}
