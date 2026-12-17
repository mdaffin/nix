{
  config,
  lib,
  pkgs,
  ...
}:
let
  sandboxHome = config.home.homeDirectory;

  agentTools = with pkgs; [
    jq
    statix
    deadnix
    less
    lesspipe
    file
    tree
    nix
    nixfmt
    git
    gnugrep
    gnused
    findutils
    ripgrep
    diffutils
    bash
    nushell
    coreutils
    dprint
    dprint-plugins.dprint-plugin-markdown
  ];

  gitConfig = pkgs.writeText "ai-agent-gitconfig" ''
    [user]
      name = nous
      email = github.palpable@so3.uk
    [safe]
      directory = *
  '';

  qwenBudget = label: ctx: {
    name = "Qwen4 (${label})";
    limit.context = ctx;
    limit.output = 12000;
    capabilities.reasoning = {
      supported = true;
      effort = [
        "low"
        "high"
        "xhigh"
        "off"
      ];
    };
  };

  opencodeConfig = pkgs.writeText "opencode.json" (
    builtins.toJSON {
      "$schema" = "https://opencode.ai/config.json";
      compaction = {
        auto = true;
        background = false;
      };
      model = "llamacpp/qwen4";
      providers.llamacpp = {
        name = "llama.cpp (local)";
        package = "aisdk:@ai-sdk/openai-compatible";
        settings.baseURL = "http://127.0.0.1:11435/v1";
        reasoningEffort = "xhigh";
        models = {
          "qwen4" = qwenBudget "115k" 115000;
          "qwen4-80k" = qwenBudget "80k" 80000;
          "qwen4-125k" = qwenBudget "120k" 125000;
          "qwen4-150k" = qwenBudget "150k" 150000;
          "qwen4-200k" = qwenBudget "200k" 200000;
        };
      };
    }
  );

  opencodeCliConfig = pkgs.writeText "cli.json" (
    builtins.toJSON {
      session = {
        sidebar = "hide";
        scrollbar = false;
        submit_scroll = "bottom";
        thinking = "show";
        grouping = "auto";
        image_preview = false;
        tps = true;
        markdown = "rendered";
        new_location = "launch";
        permissions = "prompt";
      };
      keybinds = {
        app_exit = [
          "ctrl+d"
          "<leader>q"
        ];
      };
    }
  );

  # Tools available in the sandbox. Nothing from the host system profile is
  # visible; project-specific tools come from the project flake dev shell.
  basePath = lib.makeBinPath ([ pkgs.opencode ] ++ agentTools);

  # Wrap opencode in bubblewrap: fresh namespaces, throwaway home, the
  # project directory as the only writable path. opencode's own data
  # directory (~/.local/share/opencode) is bound through so sessions
  # persist; the rest of $HOME stays ephemeral. The network namespace is
  # shared with the host so the agent can reach the llama.cpp server on
  # 127.0.0.1:11435 (and the internet); closing that gap needs a
  # unix-socket bridge into a private netns.
  #
  # Usage: opencode-sandbox [--project DIR] [OPENCODE_ARGS...]
  sandbox = pkgs.writeScriptBin "opencode-sandbox" ''
    #!${lib.getExe pkgs.nushell}

    def --wrapped main [--project: string = ".", ...args: string] {
      let project = $project | path expand

      # The data bind below needs its source to exist on the host.
      mkdir ${sandboxHome}/.local/share/opencode

      let bwrap_args = [
        "--unshare-all"
        "--share-net"
        "--die-with-parent"
        "--clearenv"
        "--dev" "/dev"
        "--proc" "/proc"
        "--tmpfs" "/tmp"
        "--tmpfs" "/run"
        "--ro-bind" "/nix/store" "/nix/store"
        "--symlink" "${pkgs.bash}/bin/sh" "/bin/sh"
        "--symlink" "${pkgs.coreutils}/bin/env" "/usr/bin/env"
        "--ro-bind-try" "/etc/static" "/etc/static"
        "--ro-bind-try" "/etc/passwd" "/etc/passwd"
        "--ro-bind-try" "/etc/group" "/etc/group"
        "--ro-bind-try" "/etc/resolv.conf" "/etc/resolv.conf"
        "--ro-bind-try" "/etc/nsswitch.conf" "/etc/nsswitch.conf"
        "--ro-bind-try" "/etc/hosts" "/etc/hosts"
        "--ro-bind-try" "/etc/ssl/certs" "/etc/ssl/certs"
        "--ro-bind-try" "/sys" "/sys"
        # Throwaway home; only the binds below exist inside it.
        "--tmpfs" "${sandboxHome}"
        # opencode config, including skills installed by agent-skills.
        "--ro-bind" "${sandboxHome}/.config/opencode" "${sandboxHome}/.config/opencode"
        # opencode data (sessions, logs); persists across runs.
        "--bind" "${sandboxHome}/.local/share/opencode" "${sandboxHome}/.local/share/opencode"
        "--ro-bind" "${gitConfig}" "${sandboxHome}/.config/git/config"
        "--ro-bind" "${sandboxHome}/.config/git/ignore" "${sandboxHome}/.config/git/ignore"
        "--ro-bind" "${sandboxHome}/.config/dprint" "${sandboxHome}/.config/dprint"
        "--setenv" "HOME" "${sandboxHome}"
      ]

      # Pass terminal settings through; --clearenv drops everything else.
      let passthrough = ["TERM" "COLORTERM" "LANG" "LC_ALL" "TZ"]
        | where {|n| $n in $env}
        | each {|n| ["--setenv" $n ($env | get $n)]}
        | flatten

      # Realise the project flake dev shell outside the sandbox (the sandbox
      # has no nix daemon) and hand its environment in. Only store paths are
      # kept on PATH so host locations never leak in.
      let skip = ["HOME" "PATH" "PWD" "OLDPWD" "SHELL" "TMPDIR" "TMP" "TEMP" "TEMPDIR" "NIX_BUILD_TOP" "NIX_STORE" "TERM" "SHLVL" "_"]
      let dev = if ($project | path join "flake.nix" | path exists) {
        try {
          ^nix print-dev-env --json $project | from json | get variables
        } catch {
          print -e "warning: could not load the project dev shell; continuing without it"
          {}
        }
      } else { {} }
      let dev_vars = $dev
        | transpose name spec
        | where {|v| $v.spec.type == "exported" and ($v.name not-in $skip) and (($v.spec.value | describe) == "string")}
      let dev_args = $dev_vars
        | each {|v| ["--setenv" $v.name $v.spec.value]}
        | flatten
      let dev_path = if "PATH" in $dev {
        $dev.PATH.value | split row ":" | where {|p| $p starts-with "/nix/store/"}
      } else { [] }
      let path = ($dev_path | append "${basePath}" | str join ":")

      let cmd = [
        ...$passthrough ...$dev_args ...$bwrap_args
        "--setenv" "PATH" $path
        "--bind" $project $project
        "--chdir" $project
        # --standalone: private per-instance server, no port collision.
        "${lib.getExe pkgs.opencode}" "--standalone" ...$args
      ]
      exec ${pkgs.bubblewrap}/bin/bwrap ...$cmd
    }
  '';
in
{
  imports = [ ./ai/agents-skills.nix ];

  config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    xdg.configFile."opencode/opencode.json".source = "${opencodeConfig}";
    xdg.configFile."opencode/cli.json".source = "${opencodeCliConfig}";

    # Skills and agents live in ./ai/agents-skills.nix; install them for opencode.
    programs.agent-skills.targets.opencode.enable = true;

    home.packages = [
      pkgs.opencode
      sandbox
    ];
  };
}
