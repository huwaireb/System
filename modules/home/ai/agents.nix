{
  lib,
  pkgs,
  inputs,
  config,
  ...
}:
let
  agentPackages = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
in
lib.mkIf config.ai.agents.enable {
  home.packages = [
    agentPackages.codex
    agentPackages.codex-acp
    agentPackages.claude-code
    agentPackages.claude-agent-acp
    agentPackages.opencode
    agentPackages.grok
  ];
}
