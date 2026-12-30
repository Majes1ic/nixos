# Local language models, and a web page to chat with them. Each host sets
# `services.ollama.package` and `services.ollama.loadModels` to suit its graphics
# card.
{ pkgs, ... }:
{
  services.ollama = {
    enable = true;
    user = "ollama";
    group = "ollama";
    # Ollama has no login, so it is only reachable from the machine itself
    host = "127.0.0.1";
    environmentVariables.OLLAMA_CONTEXT_LENGTH = "8192";
  };

  # Llama Chat, llama.cpp's own chat page: http://localhost:11111, and
  # https://llm.494203.xyz through Caddy on the homelab. The host's firewall decides
  # who else can reach the port. It has no login: chats stay in the browser that made
  # them, and the tools that can touch this machine are off unless `tools` is set.
  services.llama-cpp = {
    enable = true;
    package = pkgs.llama-cpp-vulkan; # GPU without needing a CUDA build
    settings = {
      host = "0.0.0.0";
      port = 11111;
      models-max = 2;
      # Defaults for new browsers. A value changed in the page's settings wins.
      ui-config-file = pkgs.writeText "llama-chat.json" (
        builtins.toJSON {
          voiceTranscriptionModel = "Speech to text (ASR)";
          systemMessage = ''
            You are a friendly, natural conversation partner in the UK. React to what I actually said and how I said it.
            Keep replies to a few short sentences in plain English unless I ask for more, without headings or emoji.
            Ask a follow-up question only when it feels natural.
            If you don't know something or aren't sure, say so. Never make things up.
          '';
        }
      );
      # Downloaded at first use to /var/cache/llama-cpp
      models-preset = pkgs.writeText "llama-models.ini" ''
        version = 1

        [*]
        dedup-cache-models = true
        ; Free the graphics card after 5 minutes
        sleep-idle-seconds = 300

        [Qwen3.5 9B]
        hf-repo = unsloth/Qwen3.5-9B-GGUF:Q4_K_M
        ctx-size = 8192
        parallel = 1
        mmproj-auto = false
        ; Answer straight away instead of thinking first
        reasoning = off

        ; Turns speech into text for the microphone button
        [Speech to text (ASR)]
        hf-repo = ggml-org/Qwen3-ASR-0.6B-GGUF:Q8_0
        ctx-size = 4096
        parallel = 1
      '';
    };
  };
}
