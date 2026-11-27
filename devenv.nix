{ pkgs, ... }:

{
  packages = with pkgs; [
    gnumake
    kustomize
    kubectl
    yamllint
    python3
    jq
  ];

  enterShell = ''
    echo "komga-k8s dev shell loaded"
    echo "Tools: make, kustomize, kubectl, yamllint, python3, jq"
  '';

  treefmt = {
    enable = true;
    config = {
      programs = {
        nixfmt.enable = true;
        prettier = {
          enable = true;
          includes = [ "devenv.yaml" ];
        };
      };
      settings.global.excludes = [
        "devenv.lock"
        "skills-lock.json"
      ];
    };
  };

  git-hooks.hooks = {
    treefmt.enable = true;
    deadnix.enable = true;
    statix.enable = true;
    actionlint.enable = true;
    check-yaml = {
      enable = true;
      args = [ "--allow-multiple-documents" ];
    };
    check-json.enable = true;
    yamllint = {
      enable = true;
      settings = {
        strict = false;
        configPath = ".yamllint.yaml";
      };
    };
  };

  enterTest = ''
    set -euo pipefail
    make --version >/dev/null
    kustomize version >/dev/null
    kubectl version --client >/dev/null
    yamllint --version >/dev/null
    python3 --version >/dev/null
    jq --version >/dev/null
    kustomize build k8s/base >/dev/null
    kustomize build k8s/overlays/prod >/dev/null
    yamllint -c .yamllint.yaml .
    python3 -m py_compile scripts/get-image-digest.py
  '';
}
