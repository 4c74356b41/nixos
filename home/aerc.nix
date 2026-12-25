{
  config,
  lib,
  pkgs,
  ...
}:
let
  xdgOpen = lib.getExe' pkgs.xdg-utils "xdg-open";
  mailPython = pkgs.python3.withPackages (ps: [ ps.secretstorage ]);

  # Reads a per-account password from RAM-only $XDG_RUNTIME_DIR/mail/creds/<slug>
  # so mbsync (PassCmd) and aerc (outgoing-cred-cmd) never hit shell/INI escaping
  # quirks and passwords never touch disk.
  mailCred = pkgs.writeShellScriptBin "mail-cred" ''
    set -eu
    slug="''${1:?usage: mail-cred <account-slug>}"
    runtime_dir="''${XDG_RUNTIME_DIR:-/run/user/$(${pkgs.coreutils}/bin/id -u)}/mail"
    cred_file="$runtime_dir/creds/$slug"
    if [ ! -r "$cred_file" ]; then
      printf 'mail-cred: credential for %s not cached in %s (unlock KeePassXC and run mail-sync)\n' \
        "$slug" "$runtime_dir" >&2
      exit 1
    fi
    exec ${pkgs.coreutils}/bin/cat "$cred_file"
  '';

  mailSync = pkgs.writeScriptBin "mail-sync" ''
    #!${lib.getExe' mailPython "python3"}
    import argparse
    import fcntl
    import os
    from pathlib import Path
    import re
    import subprocess
    import sys
    from urllib.parse import quote, urlparse

    import secretstorage

    MBSYNC_BIN = ${builtins.toJSON (lib.getExe' pkgs.isync "mbsync")}
    MAIL_CRED_BIN = ${builtins.toJSON (lib.getExe mailCred)}
    MAIL_SYNC_SELF = ${builtins.toJSON "${config.home.profileDirectory}/bin/mail-sync"}
    CA_BUNDLE = ${builtins.toJSON "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"}
    MAILDIR_ROOT = Path.home() / ".local" / "share" / "mail"
    AERC_ACCOUNTS_LINK = Path.home() / ".config" / "aerc" / "accounts.conf"

    SETUP_HINT = """\
    No mail accounts found in KeePassXC Secret Service (FdoSecrets).

    To add an account in KeePassXC:
      1. Database -> Database Settings -> Secret Service Integration:
         expose the group holding your mail entries (e.g. a "Mail" group).
      2. Create an entry with:
           Title:     Yandex Business   (or Gmail, etc.)
           UserName:  you@domain.com
           Password:  <app password>
      3. Under Advanced -> Additional Attributes, add:
           imap_host = imap.yandex.com  (or imap.yandex.ru / imap.gmail.com)
         Optional overrides: imap_port, smtp_host, smtp_port, real_name, from, copy_to
      4. Unlock KeePassXC and run `mail-sync` (or launch `aerc`).
    """


    def runtime_dir() -> Path:
        xdg = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
        path = Path(xdg) / "mail"
        path.mkdir(mode=0o700, parents=True, exist_ok=True)
        os.chmod(path, 0o700)
        return path


    def write_private(path: Path, content: str) -> None:
        path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                fh.write(content)
            os.chmod(tmp, 0o600)
            os.replace(tmp, path)
        finally:
            if tmp.exists():
                tmp.unlink(missing_ok=True)


    def norm_attrs(raw: dict[str, str]) -> dict[str, str]:
        out: dict[str, str] = {}
        for k, v in raw.items():
            key = k[5:] if k.startswith("KPH: ") else k
            key = key.strip().lower()
            if key and key not in out:
                out[key] = v.strip()
        return out


    def make_slug(name: str, used: set[str]) -> str:
        base = re.sub(r"[^a-zA-Z0-9._-]+", "-", name).strip("-").lower() or "mail"
        slug = base
        idx = 2
        while slug in used:
            slug = f"{base}-{idx}"
            idx += 1
        used.add(slug)
        return slug


    def mbsync_quote(value: str) -> str:
        escaped = value.replace("\\", "\\\\").replace('"', '\\"')
        return f'"{escaped}"'


    def derive_smtp_host(imap_host: str) -> str:
        lower = imap_host.lower()
        if lower.startswith("imap."):
            return "smtp." + imap_host[5:]
        return imap_host


    def is_gmail(host: str) -> bool:
        h = host.lower()
        return h == "imap.gmail.com" or h.endswith(".gmail.com") or h.endswith("googlemail.com")


    def is_yandex(host: str) -> bool:
        h = host.lower()
        return h.endswith("yandex.com") or h.endswith("yandex.ru") or h.endswith("yandex.net")


    def read_keepass_accounts() -> tuple[str, list[dict]]:
        """Return (state, accounts) where state is 'ok', 'locked', or 'unavailable'."""
        try:
            conn = secretstorage.dbus_init()
        except Exception:
            return ("unavailable", [])

        try:
            collections = list(secretstorage.get_all_collections(conn))
            if not collections:
                return ("unavailable", [])

            seen_paths: set[str] = set()
            unlocked_any = False
            used_slugs: set[str] = set()
            accounts: list[dict] = []

            for col in collections:
                if col.collection_path in seen_paths:
                    continue
                seen_paths.add(col.collection_path)
                if col.is_locked():
                    continue
                unlocked_any = True

                for item in col.get_all_items():
                    if item.is_locked():
                        continue
                    attrs = norm_attrs(item.get_attributes() or {})
                    if attrs.get("mail_sync", "").lower() in ("false", "0", "no", "off"):
                        continue

                    imap_host = attrs.get("imap_host", "")
                    url_port = None
                    url_scheme = ""
                    raw_url = attrs.get("url", "")
                    if not imap_host and raw_url.lower().startswith(("imaps://", "imap://")):
                        parsed = urlparse(raw_url)
                        imap_host = parsed.hostname or ""
                        url_port = parsed.port
                        url_scheme = parsed.scheme.lower()

                    if not imap_host:
                        continue

                    username = attrs.get("username", "")
                    secret = item.get_secret().decode("utf-8")
                    if not username or not secret:
                        continue

                    title = (attrs.get("title") or item.get_label() or username).strip()
                    title = title.replace("[", "(").replace("]", ")")
                    slug = make_slug(title, used_slugs)

                    imap_port = int(attrs.get("imap_port") or url_port or (143 if url_scheme == "imap" else 993))
                    imap_tls = attrs.get("imap_tls") or ("STARTTLS" if imap_port == 143 else "IMAPS")
                    smtp_host = attrs.get("smtp_host") or derive_smtp_host(imap_host)
                    smtp_port = int(attrs.get("smtp_port") or 465)
                    smtp_scheme = attrs.get("smtp_scheme") or ("smtp" if smtp_port == 587 else "smtps")

                    real_name = attrs.get("real_name", "")
                    from_addr = attrs.get("from") or (f"{real_name} <{username}>" if real_name else username)

                    gmail = is_gmail(imap_host)
                    yandex = is_yandex(imap_host)

                    if "copy_to" in attrs:
                        raw_copy = attrs["copy_to"]
                        copy_to = "" if raw_copy.lower() in ("none", "off", "false", "") else raw_copy
                    elif gmail or yandex:
                        # Gmail and Yandex SMTP automatically save sent messages to Sent.
                        copy_to = ""
                    else:
                        copy_to = "Sent"

                    postpone = attrs.get("postpone") or "Drafts"
                    pipeline_depth = attrs.get("pipeline_depth") or ("1" if yandex else "")
                    patterns = attrs.get("patterns") or (
                        '* "![Gmail]/All Mail" "![Gmail]/Important" "![Gmail]/Starred"' if gmail else "*"
                    )
                    max_messages = attrs.get("max_messages", "")

                    accounts.append(
                        {
                            "title": title,
                            "slug": slug,
                            "username": username,
                            "password": secret,
                            "imap_host": imap_host,
                            "imap_port": imap_port,
                            "imap_tls": imap_tls,
                            "smtp_host": smtp_host,
                            "smtp_port": smtp_port,
                            "smtp_scheme": smtp_scheme,
                            "from_addr": from_addr,
                            "copy_to": copy_to,
                            "postpone": postpone,
                            "pipeline_depth": pipeline_depth,
                            "patterns": patterns,
                            "max_messages": max_messages,
                            "is_gmail": gmail,
                            "is_yandex": yandex,
                        }
                    )

            if not unlocked_any:
                return ("locked", [])
            accounts.sort(key=lambda a: a["title"].lower())
            return ("ok", accounts)
        except Exception:
            return ("unavailable", [])
        finally:
            conn.close()


    def render_configs(rdir: Path, accounts: list[dict]) -> None:
        creds_dir = rdir / "creds"
        creds_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
        os.chmod(creds_dir, 0o700)

        mbsync_blocks: list[str] = ["# Generated from KeePassXC (RAM-only)\n"]
        aerc_blocks: list[str] = ["# Generated from KeePassXC (RAM-only)\n"]
        active_slugs: set[str] = set()

        for acc in accounts:
            slug = acc["slug"]
            active_slugs.add(slug)
            maildir = MAILDIR_ROOT / slug
            maildir.mkdir(mode=0o700, parents=True, exist_ok=True)
            os.chmod(maildir, 0o700)
            for sub in ("cur", "new", "tmp"):
                (maildir / "INBOX" / sub).mkdir(mode=0o700, parents=True, exist_ok=True)

            write_private(creds_dir / slug, acc["password"] + "\n")

            acct_lines = [
                f"IMAPAccount {slug}",
                f"Host {acc['imap_host']}",
                f"Port {acc['imap_port']}",
                f"User {mbsync_quote(acc['username'])}",
                f"PassCmd {mbsync_quote(f'{MAIL_CRED_BIN} {slug}')}",
                f"TLSType {acc['imap_tls']}",
                f"CertificateFile {CA_BUNDLE}",
                "Timeout 60",
            ]
            if acc["pipeline_depth"]:
                acct_lines.append(f"PipelineDepth {acc['pipeline_depth']}")

            channel_lines = [
                f"Channel {slug}",
                f"Far :{slug}-remote:",
                f"Near :{slug}-local:",
                f"Patterns {acc['patterns']}",
                "Create Both",
                "Expunge Both",
                "Remove Both",
                "CopyArrivalDate yes",
                "SyncState *",
            ]
            if acc["max_messages"]:
                channel_lines.append(f"MaxMessages {acc['max_messages']}")
                channel_lines.append("ExpireUnread yes")

            mbsync_blocks.append(
                "\n".join(
                    acct_lines
                    + [
                        "",
                        f"IMAPStore {slug}-remote",
                        f"Account {slug}",
                        "",
                        f"MaildirStore {slug}-local",
                        f"Path {maildir}/",
                        f"Inbox {maildir}/INBOX",
                        "SubFolders Verbatim",
                        "",
                    ]
                    + channel_lines
                    + [""]
                )
            )

            encoded_user = quote(acc["username"], safe="")
            outgoing = f"{acc['smtp_scheme']}://{encoded_user}@{acc['smtp_host']}:{acc['smtp_port']}"
            default_folder = "Inbox" if acc["is_gmail"] else "INBOX"
            aerc_lines = [
                f"[{acc['title']}]",
                f"source = maildir://{maildir}",
                f"outgoing = {outgoing}",
                f"outgoing-cred-cmd = {MAIL_CRED_BIN} {slug}",
                f"default = {default_folder}",
                f"from = {acc['from_addr']}",
                f"postpone = {acc['postpone']}",
                f"check-mail-cmd = {MAIL_SYNC_SELF} --sync-only",
                "check-mail-timeout = 5m",
            ]
            if acc["copy_to"]:
                aerc_lines.append(f"copy-to = {acc['copy_to']}")

            if acc["is_gmail"]:
                fmap = rdir / f"folder-map-{slug}"
                write_private(
                    fmap,
                    "\n".join(
                        [
                            "Inbox = INBOX",
                            "Sent = [Gmail]/Sent Mail",
                            "Drafts = [Gmail]/Drafts",
                            "Trash = [Gmail]/Trash",
                            "Spam = [Gmail]/Spam",
                            "",
                        ]
                    ),
                )
                aerc_lines.append(f"folder-map = {fmap}")
                aerc_lines.append("folders-sort = Inbox,Sent,Drafts,Trash,Spam")
            else:
                aerc_lines.append("folders-sort = INBOX,Sent,Drafts,Trash,Spam")

            aerc_blocks.append("\n".join(aerc_lines + [""]))

        for stale in creds_dir.iterdir():
            if stale.name not in active_slugs:
                stale.unlink(missing_ok=True)

        write_private(rdir / "mbsyncrc", "\n".join(mbsync_blocks))
        write_private(rdir / "accounts.conf", "\n".join(aerc_blocks))

        AERC_ACCOUNTS_LINK.parent.mkdir(parents=True, exist_ok=True)
        target = rdir / "accounts.conf"
        if not (AERC_ACCOUNTS_LINK.is_symlink() and AERC_ACCOUNTS_LINK.readlink() == target):
            tmp_link = AERC_ACCOUNTS_LINK.with_name(f".accounts.conf.link.{os.getpid()}")
            if tmp_link.exists() or tmp_link.is_symlink():
                tmp_link.unlink()
            os.symlink(target, tmp_link)
            os.replace(tmp_link, AERC_ACCOUNTS_LINK)


    def run_mbsync(rdir: Path, quiet: bool, warn_on_notice: bool = False) -> int:
        mbsyncrc = rdir / "mbsyncrc"
        if not mbsyncrc.exists():
            return 0
        cmd = [MBSYNC_BIN, "-c", str(mbsyncrc), "-a"]
        if not quiet:
            proc = subprocess.run(cmd, check=False)
            return proc.returncode
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        output = (proc.stdout + "\n" + proc.stderr).strip()
        if output:
            write_private(rdir / "last-sync.log", output + "\n")
        notices = [
            line.strip()
            for line in output.splitlines()
            if line.strip().startswith(("Notice:", "Error:", "IMAP error:", "Maildir error:", "Socket error:"))
        ]
        if proc.returncode != 0:
            msg = notices[-1] if notices else f"mbsync exited with {proc.returncode}"
            print(f"mail-sync failed: {msg} (see {rdir / 'last-sync.log'})", file=sys.stderr)
            return proc.returncode
        if warn_on_notice and notices:
            print(f"mail-sync warning: {notices[-1]} (see {rdir / 'last-sync.log'})", file=sys.stderr)
            return 1
        return 0


    def maildirs_empty(accounts: list[dict]) -> bool:
        for acc in accounts:
            inbox = MAILDIR_ROOT / acc["slug"] / "INBOX"
            for sub in ("cur", "new"):
                d = inbox / sub
                if d.exists() and any(d.iterdir()):
                    return False
        return True


    def show_status(rdir: Path) -> int:
        state, accounts = read_keepass_accounts()
        print(f"KeePassXC FdoSecrets: {state}")
        if state == "ok":
            print(f"Exposed mail entries: {len(accounts)}")
            for acc in accounts:
                kind = "gmail" if acc["is_gmail"] else ("yandex" if acc["is_yandex"] else "imap")
                print(
                    f"  - {acc['title']} ({kind}): {acc['username']} -> "
                    f"{acc['imap_host']}:{acc['imap_port']} / {acc['smtp_host']}:{acc['smtp_port']}"
                )
        cached = (rdir / "accounts.conf").exists()
        print(f"RAM runtime config ({rdir}): {'present' if cached else 'not loaded yet'}")
        return 0


    def main() -> int:
        os.umask(0o077)
        parser = argparse.ArgumentParser(description="Sync mail from KeePassXC FdoSecrets via mbsync")
        parser.add_argument("--background", action="store_true", help="Non-interactive systemd timer mode")
        parser.add_argument("--sync-only", action="store_true", help="Quiet sync for aerc check-mail-cmd")
        parser.add_argument("--ensure", action="store_true", help="Ensure aerc accounts.conf exists before launch")
        parser.add_argument("--status", action="store_true", help="Show KeePassXC and runtime sync status")
        args = parser.parse_args()

        rdir = runtime_dir()
        if args.status:
            return show_status(rdir)

        lock_path = rdir / ".sync.lock"
        lock_fd = os.open(lock_path, os.O_CREAT | os.O_RDWR, 0o600)
        try:
            lock_flags = fcntl.LOCK_EX | (fcntl.LOCK_NB if args.background else 0)
            try:
                fcntl.flock(lock_fd, lock_flags)
            except BlockingIOError:
                return 0

            if args.ensure:
                if (rdir / "accounts.conf").exists():
                    return 0
                while True:
                    state, accounts = read_keepass_accounts()
                    if state == "ok":
                        if not accounts:
                            print(SETUP_HINT, file=sys.stderr)
                            return 1
                        render_configs(rdir, accounts)
                        if maildirs_empty(accounts):
                            print("Running initial mail sync from KeePassXC accounts...", file=sys.stderr)
                            run_mbsync(rdir, quiet=False)
                        return 0
                    if not sys.stdin.isatty():
                        print(
                            "mail-sync: KeePassXC is locked or not running; unlock KeePassXC and run `mail-sync`.",
                            file=sys.stderr,
                        )
                        return 1
                    print(
                        f"KeePassXC Secret Service is {state}. Unlock KeePassXC, then press Enter (Ctrl-C to cancel)...",
                        file=sys.stderr,
                    )
                    try:
                        input()
                    except (EOFError, KeyboardInterrupt):
                        return 1

            state, accounts = read_keepass_accounts()
            if state == "ok" and accounts:
                render_configs(rdir, accounts)
            elif not (rdir / "mbsyncrc").exists():
                if args.background or args.sync_only:
                    return 0
                if state == "ok":
                    print(SETUP_HINT, file=sys.stderr)
                else:
                    print(
                        f"mail-sync: KeePassXC Secret Service is {state}. Unlock KeePassXC and re-run `mail-sync`.",
                        file=sys.stderr,
                    )
                return 1

            return run_mbsync(
                rdir,
                quiet=(args.background or args.sync_only),
                warn_on_notice=args.sync_only,
            )
        finally:
            os.close(lock_fd)


    if __name__ == "__main__":
        sys.exit(main())
  '';

  aercWrapped = pkgs.symlinkJoin {
    name = "aerc-with-keepassxc";
    paths = [ pkgs.aerc ];
    meta.mainProgram = "aerc";
    postBuild = ''
      rm -f "$out/bin/aerc" "$out/share/applications/aerc.desktop"
      cat > "$out/bin/aerc" <<'EOF'
      #!${pkgs.bash}/bin/bash
      set -euo pipefail
      ${lib.getExe mailSync} --ensure
      exec ${lib.getExe pkgs.aerc} "$@"
      EOF
      chmod +x "$out/bin/aerc"
    '';
  };
in
{
  programs.aerc = {
    enable = true;
    package = aercWrapped;

    # Accounts live in RAM-only $XDG_RUNTIME_DIR/mail/accounts.conf (generated
    # from KeePassXC FdoSecrets by `mail-sync`) — never in Nix store or git.
    extraConfig = {
      general = {
        default-save-path = "~/downloads";
      };
      ui = {
        mouse-enabled = true;
        threading-enabled = true;
        force-client-threads = true;
        fuzzy-complete = true;
        sidebar-width = 22;
        styleset-name = "sharp";
        message-list-split = "horizontal 12";
        timestamp-format = "2006-01-02 15:04";
        this-day-time-format = "15:04";
        this-week-time-format = "Mon 15:04";
        this-year-time-format = "Jan 02";
        empty-message = "(no messages)";
      };
      viewer = {
        alternatives = "text/plain,text/html";
        header-layout = "From|To,Cc|Bcc,Date,Subject";
      };
      compose = {
        editor = "${lib.getExe' config.programs.vscode.package "code"} --wait";
        reply-to-self = false;
      };
      filters = {
        "text/plain" = "colorize";
        "text/calendar" = "calendar";
        "message/delivery-status" = "colorize";
        "message/rfc822" = "colorize";
        # Built-in aerc `html` filter runs w3m isolated via dante/socksify so
        # HTML emails cannot load remote images or tracking pixels.
        "text/html" = "html | colorize";
      };
      openers = {
        "x-scheme-handler/http*" = "${xdgOpen} {}";
        "application/pdf" = "${xdgOpen} {}";
      };
    };
  };

  home.packages = [
    pkgs.isync
    mailCred
    mailSync
  ];

  # Launch aerc from fuzzel onto workspace 3 (see home/sway.nix assigns."3").
  xdg.desktopEntries.aerc = {
    name = "aerc";
    genericName = "Email Client";
    comment = "Terminal email client synced from KeePassXC";
    exec = "${lib.getExe pkgs.foot} --app-id=aerc -T aerc ${lib.getExe aercWrapped}";
    terminal = false;
    categories = [
      "Network"
      "Email"
    ];
  };

  # Extend upstream aerc default keybindings with intuitive navigation + manual sync.
  xdg.configFile."aerc/binds.conf" = {
    force = true;
    text =
      let
        upstreamBinds = builtins.readFile "${pkgs.aerc}/share/aerc/binds.conf";
      in
      ''
        <A-Left> = :prev-tab<Enter>
        <A-Right> = :next-tab<Enter>
        <F5> = :check-mail<Enter>
      ''
      + builtins.replaceStrings
        [
          "\\[t = :prev-tab<Enter>\n"
          "\\]t = :next-tab<Enter>\n"
          "[messages]\n"
        ]
        [
          ""
          ""
          ''
            [messages]
            <A-Up> = :prev-folder<Enter>
            <A-Down> = :next-folder<Enter>
            <Del> = :delete<Enter>
            <A-Del> = :choose -o y 'Really delete this folder?' 'rmdir -f'<Enter>
            } = :read -t<Enter>
          ''
        ]
        upstreamBinds;
  };

  xdg.configFile."aerc/stylesets/sharp" = {
    force = true;
    text = ''
      # High-contrast unread vs read styling
      msglist_unread.fg=#ffeb3b
      msglist_unread.bold=true
      msglist_unread.selected.fg=#000000
      msglist_unread.selected.bg=#ffeb3b
      msglist_unread.selected.bold=true

      msglist_read.fg=#888888
      msglist_read.selected.fg=#ffffff
      msglist_read.selected.bg=#444444

      dirlist_unread.fg=#ffeb3b
      dirlist_unread.bold=true
    '';
  };

  systemd.user.services.mail-sync = {
    Unit = {
      Description = "Sync mail via mbsync (KeePassXC Secret Service)";
      After = [ "network-online.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${mailSync}/bin/mail-sync --background";
    };
  };

  systemd.user.timers.mail-sync = {
    Unit.Description = "Run mail-sync every 6 hours";
    Timer = {
      OnBootSec = "10m";
      OnUnitActiveSec = "6h";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
