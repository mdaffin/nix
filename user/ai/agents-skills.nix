{
  config,
  lib,
  inputs,
  ...
}:
let
  cfg = config.programs.agent-skills;

  subdirs =
    path: lib.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir path));

  # Every skill we ship, as name -> directory containing its SKILL.md.
  allSkills = {
    nushell-pro = "${inputs.nushell-pro}";
  }
  // lib.genAttrs (subdirs "${inputs.nix-skills}/skills") (n: "${inputs.nix-skills}/skills/${n}")
  // lib.genAttrs (subdirs "${inputs.local-skills}") (n: "${inputs.local-skills}/${n}");
in
{
  options.ai.claudeSkills.enable = lib.mkEnableOption ''
    linking each shared skill into ~/.claude/skills individually.
    agent-skills would take over that whole directory, which Claude Code also
    writes to (synced skills), so Claude gets per-skill links instead'';

  config = lib.mkMerge [
    # Skills are shared by every harness. agent-skills installs them for the
    # harnesses whose target is enabled, e.g.
    #   programs.agent-skills.targets.opencode.enable = true;
    # Hosts that do not use it can set programs.agent-skills.enable = false.
    {
      programs.agent-skills = {
        enable = lib.mkDefault true;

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
      };

      # These agents use opencode frontmatter, so only install them for opencode.
      xdg.configFile = lib.mkIf (cfg.enable && cfg.targets.opencode.enable) {
        "opencode/agents/milestone-planner.md".source = ./agents/milestone-planner.md;
        "opencode/agents/milestone-implementor.md".source = ./agents/milestone-implementor.md;
        "opencode/agents/milestone-reviewer.md".source = ./agents/milestone-reviewer.md;
        "opencode/agents/plan-driver.md".source = ./agents/plan-driver.md;
        "opencode/agents/worker.md".source = ./agents/worker.md;
      };
    }

    (lib.mkIf config.ai.claudeSkills.enable {
      home.file = lib.mapAttrs' (
        name: source: lib.nameValuePair ".claude/skills/${name}" { inherit source; }
      ) allSkills;
    })
  ];
}
