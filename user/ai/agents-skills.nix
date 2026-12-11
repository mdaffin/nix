{ config, lib, ... }:
let
  cfg = config.programs.agent-skills;
in
{
  # Skills are shared by every harness. Each host picks where they are
  # installed by enabling a target, e.g.
  #   programs.agent-skills.targets.opencode.enable = true;
  #   programs.agent-skills.targets.claude.enable = true;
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
  };

  # These agents use opencode frontmatter, so only install them for opencode.
  xdg.configFile = lib.mkIf cfg.targets.opencode.enable {
    "opencode/agents/milestone-planner.md".source = ./agents/milestone-planner.md;
    "opencode/agents/milestone-implementor.md".source = ./agents/milestone-implementor.md;
    "opencode/agents/milestone-reviewer.md".source = ./agents/milestone-reviewer.md;
    "opencode/agents/plan-driver.md".source = ./agents/plan-driver.md;
    "opencode/agents/worker.md".source = ./agents/worker.md;
  };
}
