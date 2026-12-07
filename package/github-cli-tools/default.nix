{ pkgs }:
let
  githubCloneMany = pkgs.writeShellScriptBin "github-clone-many" (
    builtins.readFile ./github-clone-many.sh
  );
  githubDependabotMerge = pkgs.writeShellScriptBin "github-dependabot-merge" (
    builtins.readFile ./github-dependabot-merge.sh
  );
  githubPrBlockers = pkgs.writeShellApplication {
    name = "github-pr-blockers";
    runtimeInputs = [
      pkgs.gh
      pkgs.python3
    ];
    text = ''
      exec python3 ${./github-pr-blockers.py} "$@"
    '';
  };
  githubSyncStack = pkgs.writeShellScriptBin "github-sync-stack" (
    builtins.readFile ./github-sync-stack.sh
  );
  githubWorkflowsReferencing = pkgs.writeShellScriptBin "github-workflows-referencing" (
    builtins.readFile ./github-workflows-referencing.sh
  );
  stripGithubTimestamps = pkgs.writeShellApplication {
    name = "strip-github-timestamps";
    runtimeInputs = [ pkgs.python3 ];
    text = ''
      exec python3 ${./strip-github-timestamps.py} "$@"
    '';
  };
in
pkgs.symlinkJoin {
  pname = "github-cli-tools";
  version = "0.1.0";
  paths = [
    githubCloneMany
    githubDependabotMerge
    githubPrBlockers
    githubSyncStack
    githubWorkflowsReferencing
    stripGithubTimestamps
  ]
  ++ (with pkgs; [
    coreutils
    findutils
    gh
    gh-dash
    jq
    yq-go
  ]);
}
