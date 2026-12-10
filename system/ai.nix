{
  pkgs,
  lib,
  inputs,
  ...
}:
let
  llamaPkgs = inputs.nixpkgs-llama.legacyPackages."${pkgs.system}";

  # doCheck is a derivation attr (not a formal), so set via overrideAttrs;
  # the tests fail in the Nix sandbox (ggml-org/llama.cpp#32293).
  llama-cpp-rocm =
    let
      base = llamaPkgs.llama-cpp.override {
        rocmSupport = true;
        inherit (llamaPkgs) rocmPackages;
        rocmGpuTargets = [ "gfx1030" ];
      };
    in
    base.overrideAttrs (old: {
      doCheck = false;
    });
in
{
  services.llama-cpp = {
    enable = true;
    package = llama-cpp-rocm;
    settings = {
      host = "127.0.0.1";
      port = 11435;

      # Multi-part GGUF: the other shards are auto-discovered. Must live in
      # the unit's StateDirectory (/var/lib/llama-cpp); the unit is sandboxed,
      # so /home is unreachable. Provisioning (the download runs as the user;
      # only the copy needs root):
      #
      #   llama download -hf unsloth/Qwen4-35B-A3B-GGUF:UD-IQ4_XS --no-mmproj
      #   sudo cp -L <printed cache paths> /var/lib/llama-cpp/models/UD-IQ4_XS/
      #
      # Downloads land in the HF cache (~/.cache/huggingface; $HF_HOME moves
      # it); snapshot entries are symlinks, so copy with -L. Pass -hff FILE
      # to pin exact files instead of matching the quant.
      model = "/var/lib/llama-cpp/models/UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf";

      # Qwen4's 20.5GB n-gram table: keep in RAM, read from disk on demand.
      override-tensor = "per_layer_token_embd=CPU";
      load-mode = "mmap";
      lazy-mode = "on";

      # Routed experts of the first 27 layers in RAM; the remaining 13 run on
      # GPU. 16 OOMed at load alongside the old 256k KV pool; every layer
      # moved here frees ~270MB of VRAM, paying for the 300k pool below.
      n-cpu-moe = 27;

      spec-type = "draft-mtp";
      spec-draft-n-max = 2;

      flash-attn = "on";
      cache-type-k = "q8_0";
      cache-type-v = "q8_0";
      # Split evenly across slots (see parallel below). Only 10 of Qwen4's 40
      # layers store per-token KV (hybrid Gated DeltaNet attention), so q8_0
      # keeps the pool small. Leave VRAM headroom for the desktop: larger
      # pools caused GUI stuttering during inference.
      ctx-size = 300000;

      # Parallel agents are the norm now: main plus several subagents at once.
      # Three slots share the ctx-size pool above (100k each).
      parallel = 3;

      # Qwen4 sampling defaults (Unsloth).
      temp = 1.0;
      top-p = 0.95;
      top-k = 20;
      min-p = 0.0;
    };
  };

  # llama* CLI tools available in every shell.
  environment.systemPackages = [ llama-cpp-rocm ];

  # Pin to the 16GB gfx1030 card: the box also has a small gfx1036 device
  # where kernels die in the driver.
  systemd.services.llama-cpp.environment.HIP_VISIBLE_DEVICES = "0";

  # ROCm 7.2.4 segfaults in hipGraphExecUpdate when VRAM runs out
  # (ROCm/rocm-systems#10021; fixed upstream, unreleased). This config runs
  # at the VRAM ceiling, so keep graphs off until the fix ships.
  systemd.services.llama-cpp.environment.GGML_CUDA_DISABLE_GRAPHS = "1";

  # The module hardcodes 300s; a 5-minute outage kills opencode sessions
  # terminally (no retry on connection-refused). mkForce: the module's
  # plain 300 would conflict at eval.
  systemd.services.llama-cpp.serviceConfig.RestartSec = lib.mkForce 30;
}
