{
  config,
  lib,
  pkgs,
  ...
}:
let
  playwrightMcpJson = builtins.toJSON {
    command = "podman";
    args = [
      "run"
      "-i"
      "--rm"
      "--shm-size=2g"
      "--read-only"
      "--cap-drop=ALL"
      "--security-opt=no-new-privileges"
      "--tmpfs"
      "/tmp:rw,nosuid,nodev"
      "--tmpfs"
      "/home/node:rw,nosuid,nodev,mode=1777"
      "-v"
      "playwright-profile:/home/node/profile:U"
      "mcr.microsoft.com/playwright/mcp:latest"
      "--user-data-dir"
      "/home/node/profile"
    ];
  };
  globalIgnore = ''
    # AI / Agent Local State
    .claude

    # Nix & Direnv
    result
    result-*
    .direnv/
    **/.nixos-test-history

    # OS Generated Files
    .DS_Store
    *.DS_Store
    .DS_Store?
    ._*
    .Spotlight-V100
    .Trashes
    ehthumbs.db
    Thumbs.db
    desktop.ini

    # Temp/Backup
    *~
    *.swp
    *.swo
    *.bak
    *.backup
    *.tmp
    *.temp

    # IDE/Editor
    .vscode/settings.json
    .vscode/tasks.json
    .vscode/launch.json
    .vscode/**/*.code-snippets
    .idea/
    *.code-workspace
    .project
    .settings/
    .classpath

    # Logs/Debug
    *.log
    npm-debug.log*
    yarn-debug.log*
    yarn-error.log*
    lerna-debug.log*
    .pnpm-debug.log*

    # Dependencies & Local Env Secrets
    node_modules/
    .pnp
    .pnp.js
    .yarn/
    .env
    .env.local
    .env.development.local
    .env.test.local
    .env.production.local
    Dockerfile.*.env
    .git-credentials

    # Azure DevOps / Bicep / ARM Templates
    *.bicepparam*
    azresourcegroup.json
    aztfplan.json
    core.bicepparam.json
    bicep.*.json
    azuredeploy.parameters.json

    # Terraform
    *.tfstate
    *.tfstate.*
    .terraform/
    crash.log
    .crash.log
    override.tf
    override.tf.json
    *_override.tf
    *_override.tf.json
    .terraformrc
    terraform.rc
    .terraform.lock.hcl
    .terraform.tfstate*
    *.terraform.tfstate.backup

    # Python
    __pycache__/
    *.py[cod]
    *$py.class
    *.so
    .Python
    build/
    develop-eggs/
    dist/
    eggs/
    .eggs/
    sdist/
    wheels/
    *.egg-info/
    .installed.cfg
    *.egg
    pip-log.txt
    pip-delete-this-directory.txt

    # Python Virtual Env
    venv/
    env/
    ENV/
    env.bak/
    venv.bak/
    .venv/

    # Jupyter
    .ipynb_checkpoints/
    .ipynb_checkpoints
    *.ipynb_checkpoints

    # Pytest
    .pytest_cache/
    .coverage
    htmlcov/
    .cache
    nosetests.xml
    coverage.xml
    *.cover
    *.pytest_cache/
    hypothesis/

    # Kubernetes/Helm
    *.kubeconfig
    .kube/
    .kubeconfig
    values-local.yaml
    Chart.lock
    /charts

    # Docker Local Overrides
    docker-compose.override.yml
    docker-compose.*.yml

    # PowerShell
    *.ps1~
    pwsh_history
    PSReadLine/

    # CI/CD
    !.github/workflows/
    !.azure-pipelines/

    # Binaries/Artifacts
    *.exe
    *.exe~
    *.dll
    *.dylib
    *.dylib*

    # Testing
    coverage/
    .nyc_output
    test-results/
    test-output/

    # Azure CLI
    .azcopy/
    az-session.json

    # Ansible
    .ansible.cfg
    .ansible-lint
    .ansible-lint-cache
  '';
in
{
  home.file = {
    ".config/onedrive/config".text = ''
      sync_dir = "/home/sway/dl"
      monitor_interval = "21600"
      skip_dir = "tb"
      skip_dir = "Pictures"
      skip_dir = "Desktop"
      skip_dir = "Attachments"
      skip_dir = "ArrowBackup"
    '';

    ".config/git/config".text = ''
      [user]
          email = core@4c74356b41.com
          name = Gleb Boushev
      [core]
          eol = lf
          autocrlf = input
          excludesfile = ~/.config/git/ignore
      [pull]
          ff = only

      [push]
          autoSetupRemote = true

      [credential]
          helper = ${lib.getExe pkgs.git-credential-keepassxc} --git-groups

      [includeIf "gitdir:~/personal/"]
        path = ~/.config/git/personal

      [includeIf "gitdir:~/nixos/"]
        path = ~/.config/git/personal
    '';

    ".config/git/personal".text = ''
      [credential "https://github.com"]
        username = 4c74356b41
    '';

    ".config/git/ignore".text = globalIgnore;
    ".antigravityignore".text = globalIgnore;
    "_git/.antigravityignore".text = globalIgnore;

    ".config/powershell/Microsoft.PowerShell_profile.ps1".text = ''
      if (-not (Test-Path "$HOME/.local/share/powershell/Modules/posh-git")) {
        Register-PSRepository -Default -ErrorAction SilentlyContinue
        Set-PSRepository -Name "PSGallery" -InstallationPolicy Trusted -ErrorAction SilentlyContinue
        Install-Module "posh-git" -Force
      }

      New-Alias -Name ctj -Value ConvertTo-Json
      New-Alias -Name cfj -Value ConvertFrom-Json

      function New-BashStyleAlias([string]$name, [string]$command) {
        $sb = [scriptblock]::Create($command)
        New-Item "Function:\global:$name" -Value $sb | Out-Null
      }

      # nix
      function Get-NixGitHubToken {
        # asks the git credential helper (KeePassXC) for the GitHub PAT, falling back to gh CLI
        if (Test-Path "$HOME/.config/git-credential-keepassxc") {
          $prevPrompt = $env:GIT_TERMINAL_PROMPT
          $env:GIT_TERMINAL_PROMPT = "0"
          try {
            $out = "protocol=https`nhost=github.com`nusername=4c74356b41`n`n" | git credential fill 2>$null
            $line = $out | Where-Object { $_ -like 'password=*' }
            if ($line) { return ($line -replace '^password=', "") }
          }
          finally {
            if ($null -eq $prevPrompt) { Remove-Item Env:GIT_TERMINAL_PROMPT -ErrorAction SilentlyContinue }
            else { $env:GIT_TERMINAL_PROMPT = $prevPrompt }
          }
        }
        $ghToken = gh auth token 2>$null
        if ($LASTEXITCODE -eq 0 -and $ghToken) { return $ghToken.Trim() }
        throw 'No GitHub token from KeePassXC (unlock/configure git-credential-keepassxc) or gh CLI'
      }
      function Get-NixosRepoPath {
        if (Test-Path "$HOME/personal/nixos/flake.nix") { "$HOME/personal/nixos" }
        elseif (Test-Path "$HOME/nixos/flake.nix") { "$HOME/nixos" }
        else { throw "NixOS flake repo not found in $HOME/personal/nixos or $HOME/nixos" }
      }
      function Invoke-NixGit {
        $env:NIX_GH_TOKEN = Get-NixGitHubToken
        Push-Location (Get-NixosRepoPath)
        try {
          git -c credential.helper= -c 'credential.helper=!f() { printf "username=4c74356b41\npassword=%s\n" "$NIX_GH_TOKEN"; }; f' @args
        }
        finally {
          Pop-Location
          Remove-Item Env:NIX_GH_TOKEN -ErrorAction SilentlyContinue
        }
      }
      function nixpull { Invoke-NixGit pull --ff-only @args }
      function nixpush { Invoke-NixGit push @args }
      New-Alias -Name nxspull -Value nixpull
      New-Alias -Name nxspush -Value nixpush
      # runs as user: only writes flake.lock in the repo, so no root needed
      function nxsflake {
        $env:NIX_CONFIG = "access-tokens = github.com=$(Get-NixGitHubToken)"
        Push-Location (Get-NixosRepoPath)
        try { nix flake update @args }
        finally { Pop-Location; Remove-Item Env:NIX_CONFIG -ErrorAction SilentlyContinue }
      }
      # evaluates/builds as user, --sudo elevates only for activation
      function nxsswitch {
        Push-Location (Get-NixosRepoPath)
        try { nixos-rebuild switch --sudo --flake . @args }
        finally { Pop-Location }
      }

      # git & shell ergonomics
      Set-Location "~/_git"
      Import-Module posh-git
      $GitPromptSettings.DefaultPromptSuffix.Text = ""
      $GitPromptSettings.DefaultPromptBeforeSuffix.Text = ' [$(get-date -Format "hh:mm:ss dd-MM-yyyy")]`n'
      $GitPromptSettings.DefaultPromptPath.Text = '$( ( Get-PromptPath ) -replace "^~/_git","#" )'
      $GitPromptSettings.DefaultPromptAbbreviateGitDirectory = $true
      Set-PSReadLineOption -PredictionViewStyle ListView -PredictionSource History
      Set-PSReadLineKeyHandler -Chord Ctrl+LeftArrow  -Function BackwardWord
      Set-PSReadLineKeyHandler -Chord Ctrl+RightArrow -Function NextWord
      Set-PSReadLineKeyHandler -Chord Alt+LeftArrow  -Function BackwardWord
      Set-PSReadLineKeyHandler -Chord Alt+RightArrow -Function NextWord
      New-BashStyleAlias gtp 'git commit -am typo; git push'
      New-BashStyleAlias gtc 'git commit -am @args'
      New-BashStyleAlias gpf 'git pull --ff-only @args'
      New-BashStyleAlias gfa 'git fetch --all --prune @args'
      New-BashStyleAlias gba 'git branch -a @args'
      New-BashStyleAlias gb  'git branch @args'

      # azure
      function azrlg { az account clear && az login --tenant 2fc13e34-f03f-498b-982a-7cb446e25bc6 --subscription b4f1bf70-074c-496b-a52c-45650464eda4 @args }

      function base64-file-me ($b64, $filename = "b64.temp", $print = $true, $encode = $false) {
        if ($encode) {
          $fileBytes = [System.IO.File]::ReadAllBytes("$pwd/$filename")
          [Convert]::ToBase64String($fileBytes)
        } else {
          $bytes = [Convert]::FromBase64String($b64)
          if ($print) {
            [System.Text.Encoding]::UTF8.GetString($bytes)
          } else {
            [IO.File]::WriteAllBytes("$pwd/$filename", $bytes)
          }
        }
      }

      # bluetooth audio recovery (keeps Chromium/Pulse clients connected)
      function Reset-BtAudio {
        param([string]$Mac = 'E4:58:BC:7B:BF:FB')

        systemctl --user restart wireplumber
        Start-Sleep -Seconds 3

        $status = wpctl status
        if ($status -notmatch 'Bose QC|bluez5') {
          bluetoothctl disconnect $Mac | Out-Null
          Start-Sleep -Seconds 1
          bluetoothctl connect $Mac | Out-Null
          Start-Sleep -Seconds 2
        }

        wpctl status
      }
    '';

    ".config/net.imput.helium/NativeMessagingHosts/org.keepassxc.keepassxc_browser.json".text = ''
      {
        "allowed_origins": [
            "chrome-extension://pdffhmdngciaglkoonimfcmckehcpafo/",
            "chrome-extension://oboonakemofpalcgghocfoadofidjkkk/"
        ],
        "description": "KeePassXC integration with native messaging support",
        "name": "org.keepassxc.keepassxc_browser",
        "path": "/etc/profiles/per-user/${config.home.username}/bin/keepassxc-proxy",
        "type": "stdio"
      }
    '';

    ".config/Thunar/accels.scm".text = ''
      ; Map Backspace to open the parent directory
      (gtk_accel_path "<Actions>/ThunarWindow/open-parent" "BackSpace")

      ; Clear the default Backspace binding (which normally goes 'Back' in history)
      ; to prevent shortcut conflicts
      (gtk_accel_path "<Actions>/ThunarWindow/back-alt" "")
    '';
  };

  # Merge declarative MCP servers into ~/.gemini/config/mcp_config.json without
  # touching secret-bearing entries like "wallet" or storing tokens in Nix/git.
  home.activation.geminiMcpConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    (
      set -eu
      mcp_dir="${config.home.homeDirectory}/.gemini/config"
      mcp_file="$mcp_dir/mcp_config.json"
      ${lib.getExe' pkgs.coreutils "mkdir"} -p "$mcp_dir"
      tmp="$(${lib.getExe' pkgs.coreutils "mktemp"} "$mcp_dir/.mcp_config.json.XXXXXX")"
      trap '${lib.getExe' pkgs.coreutils "rm"} -f "$tmp"' EXIT
      if [ -s "$mcp_file" ]; then
        ${lib.getExe pkgs.jq} --argjson pw ${lib.escapeShellArg playwrightMcpJson} \
          '.mcpServers = ((.mcpServers // {}) + { playwright: $pw })' \
          "$mcp_file" > "$tmp"
      else
        ${lib.getExe pkgs.jq} -n --argjson pw ${lib.escapeShellArg playwrightMcpJson} \
          '{ mcpServers: { playwright: $pw } }' > "$tmp"
      fi
      ${lib.getExe' pkgs.coreutils "chmod"} 600 "$tmp"
      ${lib.getExe' pkgs.coreutils "mv"} "$tmp" "$mcp_file"
      trap - EXIT
    )
  '';

  systemd.user.tmpfiles.rules = [
    "d %h/_git 0755 - - -"
    "d %h/downloads 0755 - - -"
    "d %h/downloads/tg 0755 - - -"
    "d %h/downloads/zz 0755 - - -"
    "d %h/dl 0755 - - -"
  ];
}
