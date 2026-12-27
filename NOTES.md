## Hardware

The stack is tuned for a machine with three GPU cards and 80GB RAM

| Device | GPU | VRAM | Role |
|--------|-----|------|------|
| Vulkan0 | AMD Radeon Graphics (RADV RENOIR) | 40 GB (~21 GB free) | Large-context llama.cpp (Vulkan) |
| Vulkan1 | NVIDIA GeForce RTX 3060 Laptop | 12 GB (~4.5 GB free) | CUDA llama.cpp, ComfyUI, Magnitude, Strata |
| Vulkan2 | AMD Radeon RX 590 (RADV POLARIS10) | 8 GB (~8 GB free) | Small models (iGPU Vulkan) |

This backend is being used for several different instances of
pi-agent, openwebui, and comfyui pointed at the same hardware.

It has the following constraints

* Magnitude is outstanding at running Qwen4 NVFP on the CUDA card.  It
  seems to fail when working with AMD card or AMD alone.  In
  particularly it doesn't seem to know when to unload a card.

* Comfyui does not have RoCM drivers that will run with the AMD setup.

* Llama is slower but more stable.

* Strata is commented out, because I didn't find anything in strata
  that I couldn't find in magnitude

* The magnitude models will run multi-card but does not seem very good
  at distributing work between cards, and will run out of memory.  For
  multi-card, use the llama-multi.

* Some of the proxying does not work at passing things like reasoning
  tags or max context.  There appears to be a bug with localllm in
  that I have to always set the manual context window

# Use modes

The two modes that I have found useful are

* image generation where I set the prompt into llama-multi which sets
  a reserve for comfyui and the nvidia card

* dual workflow model - In that mode, I run one qwen4 image on the
  CUDA with magnitude and the other qwen4 with llama-amd.  Basically
  one job is in the background while the other one is interactive

# Wishlist

* I may get another card or a mining motherboard with a lot of cards

* It would be nice if litellm were set up so that I could describe the
  setup and the workflow and it would construct an optimal makeup




