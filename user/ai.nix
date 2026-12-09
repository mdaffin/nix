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

  opencodeConfig = pkgs.writeText "opencode.json" (
    builtins.toJSON {
      "$schema" = "https://opencode.ai/config.json";
      model = "llamacpp/qwen4-35b-a3b";
      providers.llamacpp = {
        name = "llama.cpp (local)";
        package = "aisdk:@ai-sdk/openai-compatible";
        settings.baseURL = "http://127.0.0.1:11435/v1";
        models."qwen4-35b-a3b" = {
          name = "Qwen4-35B-A3B";
          # limit.context must match llama.cpp's per-slot context
          # (ctx-size / parallel) from system/ai.nix.
          limit.context = 125000;
          limit.output = 14000;
          # Declare the template's accepted efforts explicitly; opencode's
          # built-in "medium" is rejected by the server.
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

  # Agent profiles for the project-planning skill's plan-driver loop
  # (executing.md). Briefs ship with the skill; profiles pin variant, mode,
  # and permissions.
  planningAgents = {
    milestone-planner = {
      description = "Expands one milestone's Description and Acceptance into commit-sized Steps written into the milestone file. Planning only: does not implement, fix, or review.";
      variant = "high";
      permissions = [
        {
          action = "shell";
          resource = "*";
          effect = "deny";
        }
        {
          action = "subagent";
          resource = "*";
          effect = "deny";
        }
      ];
    };
    milestone-implementor = {
      description = "Builds one milestone from the planner's Steps, one commit-sized step at a time: implement, validate, fix, commit, tick off. Does not redesign or review.";
      variant = "high";
      permissions = [
        {
          action = "subagent";
          resource = "*";
          effect = "deny";
        }
      ];
    };
    milestone-reviewer = {
      description = "Independently checks a completed milestone against its Acceptance and the working rules without touching code. Returns approved or concrete, actionable issues.";
      variant = "xhigh";
      permissions = [
        {
          action = "edit";
          resource = "*";
          effect = "deny";
        }
        {
          action = "subagent";
          resource = "*";
          effect = "deny";
        }
      ];
    };
    # Orchestrator for the execution loop: spawns the three roles above;
    # edits are prompt-scoped to plan files only.
    plan-driver = {
      description = "Runs an existing ./plan directory milestone-by-milestone: spawns the planner, implementor, and reviewer subagents, advances the Stage column, relays questions to the user. Does not write code.";
      variant = "high";
      mode = "primary";
      brief = "executing";
      permissions = [
        {
          action = "subagent";
          resource = "*";
          effect = "deny";
        }
        {
          action = "subagent";
          resource = "milestone-planner";
          effect = "allow";
        }
        {
          action = "subagent";
          resource = "milestone-implementor";
          effect = "allow";
        }
        {
          action = "subagent";
          resource = "milestone-reviewer";
          effect = "allow";
        }
      ];
    };
  };

  mkPlanningAgent =
    name: cfg:
    let
      mode = cfg.mode or "subagent";
      brief = builtins.readFile ./ai/skills/project-planning/${cfg.brief or name}.md;
      lines = [
        "---"
        # Quoted: a description may contain ": ", which breaks a plain
        # YAML scalar.
        "description: \"${cfg.description}\""
        "mode: ${mode}"
        "model: llamacpp/qwen4-35b-a3b#${cfg.variant}"
        "permissions:"
      ]
      ++ lib.flatten (
        map (rule: [
          "  - action: ${rule.action}"
          "    resource: \"${rule.resource}\""
          "    effect: ${rule.effect}"
        ]) cfg.permissions
      )
      ++ [
        "---"
        ""
      ];
    in
    pkgs.writeText "${name}.md" (lib.concatStringsSep "\n" lines + "\n" + brief);

  planningAgentFiles = lib.mapAttrs mkPlanningAgent planningAgents;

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
  config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    xdg.configFile."opencode/opencode.json".source = "${opencodeConfig}";
    xdg.configFile."opencode/cli.json".source = "${opencodeCliConfig}";
    xdg.configFile."opencode/agents/milestone-planner.md".source = planningAgentFiles.milestone-planner;
    xdg.configFile."opencode/agents/milestone-implementor.md".source =
      planningAgentFiles.milestone-implementor;
    xdg.configFile."opencode/agents/milestone-reviewer.md".source =
      planningAgentFiles.milestone-reviewer;
    xdg.configFile."opencode/agents/plan-driver.md".source = planningAgentFiles.plan-driver;
    # Worker for simple codebase changes; unlike the planning agents, its brief
    # lives in its own markdown under ai/agents instead of a skill.
    xdg.configFile."opencode/agents/worker.md".source = ./ai/agents/worker.md;

    programs.agent-skills = {
      enable = true;

      sources = {
        nushell-pro = {
          input = "nushell-pro";
          subdir = ".";
        };
        nix-skills = {
          input = "nix-skills";
          subdir = "skills";
        };
        local = {
          input = "local-skills";
          subdir = ".";
        };
      };

      skills.enable = [ "nushell-pro" ];
      skills.enableAll = [
        "nix-skills"
        "local"
      ];

      targets.opencode.enable = true;
    };

    home.packages = [
      pkgs.opencode
      sandbox
    ];
  };
}
