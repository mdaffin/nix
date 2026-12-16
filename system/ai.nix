{
  pkgs,
  lib,
  inputs,
  ...
}:
let
  # doCheck is a derivation attr (not a formal), so set via overrideAttrs;
  # the tests fail in the Nix sandbox (ggml-org/llama.cpp#32293).
  llama-cpp-rocm =
    let
      base = pkgs.llama-cpp.override {
        rocmSupport = true;
        inherit (pkgs) rocmPackages;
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

      override-tensor = "per_layer_token_embd=CPU";
      load-mode = "mmap";
      lazy-mode = "on";

      n-cpu-moe = 23;

      spec-type = "draft-mtp";
      spec-draft-n-max = 2;

      flash-attn = "on";
      cache-type-k = "q8_0";
      cache-type-v = "q8_0";
      ctx-size = 200000;

      parallel = 3;
      kv-unified = true;

      # Save idle slots to the prompt cache and clear their KV when a new task
      # starts (unified KV). Requires cache-ram; without it the slot's context
      # is re-prompted instead of restored. Size is in MiB.
      cache-ram = 8192;
      cache-idle-slots = true;

      # Qwen4 sampling defaults (Unsloth).
      temp = 1.0;
      top-p = 0.95;
      top-k = 20;
      min-p = 0.0;
    };
  };

  # llama* CLI tools available in every shell.
  environment.systemPackages = [ llama-cpp-rocm ];

  # Installed but not autostarted; start on demand with `systemctl start llama-cpp`.
  systemd.services.llama-cpp.wantedBy = lib.mkForce [ ];

  systemd.services.llama-cpp.environment.HIP_VISIBLE_DEVICES = "0";

  systemd.services.llama-cpp.environment.GGML_CUDA_DISABLE_GRAPHS = "1";

  systemd.services.llama-cpp.serviceConfig.RestartSec = lib.mkForce 30;
}
