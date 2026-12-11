{ pkgs, ... }:
{
  custom-hm.omp = {
    enable = true;
    extensions = [ "herdr" ];
    plugins = [ "pi-simplify" ];
  };

  home.packages = with pkgs.llm-agents; [ ];
}
