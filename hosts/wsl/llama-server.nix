# Local LLM API on the WSL box: llama.cpp's OpenAI-compatible server running
# Qwen4-35B-A3B-Uncensored on the RTX 5080, as a systemd user service (linger is
# on, so it starts at boot).
#
# It listens on 127.0.0.1 only and the tailnet reaches it as the Tailscale
# Service svc:llama, https://llama.<tailnet>.ts.net, which the system
# tailscaled terminates TLS for and proxies here (llama-tailscale-service
# below). Don't bind 0.0.0.0 instead: WSL runs in mirrored networking mode,
# which would put the port on the LAN too.
#
# One-time setup outside this repo:
#   - `sudo tailscale set --operator=$USER`, so the user service may configure
#     tailscaled.
#   - In the tailnet: define svc:llama with endpoint tcp:443, and approve this
#     host for it (or auto-approve tag:homelab in the policy's autoApprovers).
#
# Clients: base URL https://llama.<tailnet>.ts.net/v1, bearer token from
# ~/.config/llama-server/api-key (generated on first start). The same URL
# without /v1 is llama.cpp's own chat UI; paste the key into its settings.
{
  inputs,
  pkgs,
  lib,
  config,
  ...
}:

let
  # llama.cpp from cache.nixos-cuda.org rather than compiled here. That cache
  # builds nixpkgs with exactly this config (default cudaCapabilities, no
  # overrides), so changing anything here, such as narrowing the capabilities
  # to the 5080's sm_120, changes the store path and means a local compile.
  # `just cuda-cache-check` confirms a hit. Needs >= 1.1.1: 1.1.0 can't load
  # this model ("unknown pre-tokenizer type: 'qwen4'").
  inherit
    (import inputs.nixpkgs-cuda {
      inherit (pkgs.stdenv.hostPlatform) system;
      config = {
        allowUnfree = true;
        cudaSupport = true;
      };
    })
    llama-cpp
    ;

  repo = "AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF";
  quant = "AD-IQ3_S";
  modelDir = "${config.home.homeDirectory}/models/qwen4-35b-a3b-unc";
  shards = map (i: "Qwen4-35B-A3B-Uncensored-${quant}-0000${toString i}-of-00002.gguf") [
    1
    2
  ];
  lora = "Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf";
  keyFile = "${config.xdg.configHome}/llama-server/api-key";

  serviceName = "svc:llama";
  # The same mapping as a file for `tailscale serve set-config` would come back
  # as plain HTTP on port 443 (tailscale/tailscale#18381), so use the flags.
  serveArgs = "--service=${serviceName} --https=443 http://127.0.0.1:8080";
  # The distro's CLI, so it always matches the distro's tailscaled.
  tailscale = "/usr/bin/tailscale";

  # Fetches the weights (31 GB, kept out of the store) and creates the API key.
  # `hf download` skips files that are already complete, so this is quick
  # after the first run.
  prepare = pkgs.writeShellApplication {
    name = "llama-server-prepare";
    runtimeInputs = [
      pkgs.python3Packages.huggingface-hub
      pkgs.openssl
      pkgs.coreutils
    ];
    text = ''
      hf download ${repo} ${lib.escapeShellArgs (shards ++ [ lora ])} --local-dir ${modelDir}
      if [ ! -s ${keyFile} ]; then
        install -d -m 700 "$(dirname ${keyFile})"
        (umask 077; openssl rand -hex 24 > ${keyFile})
      fi
    '';
  };
in
{
  home.packages = [ llama-cpp ];

  # This box's daemon config (/etc/nix/nix.custom.conf) comes from the
  # installer, not this repo. ale is a trusted user, so the user config can add
  # the caches, which brings in cache.nixos-cuda.org for llama-cpp above. The
  # first switch after adding a cache still needs it passed by hand, e.g.
  # `-- --option extra-substituters https://cache.nixos-cuda.org`.
  xdg.configFile."nix/nix.conf".text =
    let
      caches = import ../../lib/caches.nix;
    in
    ''
      extra-substituters = ${toString caches.substituters}
      extra-trusted-public-keys = ${toString caches.trusted-public-keys}
    '';

  systemd.user.services.llama-server = {
    Unit = {
      Description = "llama.cpp server: Qwen4-35B-A3B-Uncensored (OpenAI API on 127.0.0.1:8080)";
      After = [ "network-online.target" ];
    };
    Service = {
      # WSL exposes the Windows NVIDIA driver's libcuda here, not in
      # /run/opengl-driver/lib where Nix-built CUDA programs look.
      Environment = [ "LD_LIBRARY_PATH=/usr/lib/wsl/lib" ];
      ExecStartPre = lib.getExe prepare;
      ExecStart = lib.escapeShellArgs [
        (lib.getExe' llama-cpp "llama-server")
        "--model"
        "${modelDir}/${builtins.head shards}"
        "--lora"
        "${modelDir}/${lora}"
        "--alias"
        "qwen4-35b-a3b-uncensored"
        "--host"
        "127.0.0.1"
        "--port"
        "8080"
        "--api-key-file"
        keyFile
        # All layers on the GPU except the expert weights of the first N
        # layers, which stay in RAM. 16 GB of VRAM: raise N on OOM, lower it
        # while VRAM is left over (faster).
        "--n-gpu-layers"
        "99"
        "--n-cpu-moe"
        "20"
        # OpenCode's system prompt and tool schemas alone overflow 32k.
        "--ctx-size"
        "65536"
        "--flash-attn"
        "on"
        "--cache-type-k"
        "q8_0"
        "--cache-type-v"
        "q8_0"
        "--jinja"
        "--threads"
        "16"
        "--parallel"
        "1"
        # Sampling the model card's benchmarks used.
        "--temp"
        "0.7"
        "--top-k"
        "20"
        "--top-p"
        "0.9"
      ];
      Restart = "on-failure";
      RestartSec = 10;
      # The first start downloads 31 GB in ExecStartPre.
      TimeoutStartSec = "2h";
    };
    Install.WantedBy = [ "default.target" ];
  };

  # Re-applies svc:llama on every boot and switch: clear, so a changed
  # mapping replaces the old one instead of clashing with it, then serve, which
  # also advertises it. Anything else served on the node is left alone.
  systemd.user.services.llama-tailscale-service = {
    Unit = {
      Description = "Advertise llama-server to the tailnet as ${serviceName}";
      X-Restart-Triggers = [ serveArgs ];
    };
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = [
        "-${tailscale} serve clear ${serviceName}"
        "${tailscale} serve ${serveArgs}"
      ];
      ExecStop = "${tailscale} serve drain ${serviceName}";
      # tailscaled is a system unit, which a user unit can't order itself
      # after; retry until it's up.
      Restart = "on-failure";
      RestartSec = 15;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
