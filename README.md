# ai-backend

A self-hosted AI inference backend for a multi-GPU workstation. It serves local
LLMs (llama.cpp, Ollama, Strata), image generation (ComfyUI), a LiteLLM router
that unifies all backends behind one OpenAI-compatible API, plus Open WebUI,
SearXNG search, and an optional web terminal.

## Hardware

The stack is tuned for three GPU cards:

| Device | GPU | VRAM | Role |
|--------|-----|------|------|
| Vulkan0 | AMD Radeon Graphics (RADV RENOIR) | 40 GB (~21 GB free) | Large-context llama.cpp (Vulkan) |
| Vulkan1 | NVIDIA GeForce RTX 3060 Laptop | 12 GB (~4.5 GB free) | CUDA llama.cpp, ComfyUI, Strata |
| Vulkan2 | AMD Radeon RX 590 (RADV POLARIS10) | 8 GB (~8 GB free) | Small models (iGPU Vulkan) |

## Services & ports

| Service | Port | Purpose |
|---------|------|---------|
| open-webui | `3000` | Chat UI (point it at LiteLLM) |
| litellm | `4000` | OpenAI-compatible router in front of all backends |
| ollama | `11434` | Ollama API |
| llama-cpp | `11500` | CUDA llama.cpp server (big MoE models) |
| llama-cpp-vulkan | `11501` | Vulkan llama.cpp server (AMD Radeon, long context) |
| llama-cpp-igpu | `11502` | Vulkan llama.cpp server (RX 590, small models) |
| strata | `11600` | Strata inference engine |
| magnitude | `10100` | Magnitude inference engine (CUDA, RTX 3060) |
| magnitude-vulkan | `10101` | Magnitude inference engine (CUDA + Vulkan, multi-GPU) |
| comfyui | `8188` | Image generation |
| searxng-core | `8080` | Meta-search |

All backend ports bind to `127.0.0.1` by default (see `LLAMA_CPP_BIND`,
`STRATA_BIND` in `.env`). LiteLLM reaches them over the Docker network, so the
published ports are only needed for direct access from the host.

## Quick start

```bash
# 1. Configure secrets — copy and fill in real values
cp .env.example .env   # or edit .env directly

# 2. Put GGUF models in ./models (see "Models" below)

# 3. Start everything
npm run up

# 4. Check health
docker compose ps
npm run logs
```

Open WebUI at `http://localhost:3000`. In **Admin Settings → Connections**, add
an OpenAI-compatible server pointing at `http://litellm:4000/v1` with your
`INTERNAL_API_KEY` as the API key.

## Commands

The project ships a few npm scripts that wrap common Docker Compose operations:

| Command | Description |
|---------|-------------|
| `npm run up` | Start all services in detached mode (`docker compose up -d`) |
| `npm run down` | Stop and remove all containers (`docker compose down`) |
| `npm run logs` | Follow live logs for the whole stack (`docker compose logs -f`) |
| `npm run stratamon` | Open an interactive Strata monitor inside the strata container |

You can always fall back to raw `docker compose` commands if you need finer
control (e.g. `docker compose restart llama-cpp`, `docker compose ps`).

## Models

GGUF files live in `./models` (mounted read-only into every llama.cpp and
Strata container). Each model needs a section in `models/models.ini`; the
section name is what clients request via LiteLLM (`llama_chat/<name>`, etc.).

- **MoE models** (e.g. Qwen4-35B-A3B): use `cpu-moe = true` with
  `moe-cache-mib` to keep hot experts on GPU — needs ~26 GB+ free system RAM.
- **Dense models**: set `n_gpu_layers = 99` and let them fit in VRAM.
- KV cache is quantized to `q8_0` globally to save VRAM for longer contexts.

Retired models are kept in `models-inactive/` (not mounted by default). To
bring one back, move the GGUF into `models/` and add a section to
`models/models.ini`.

## Configuration files

| File | Purpose |
|------|---------|
| `compose.yaml` | The single source of truth for all services |
| `.env` | Secrets and host-specific overrides (never commit) |
| `config/litellm_config.yml` | Router model list; backends referenced by service name |
| `config/searxng-settings.yml` | SearXNG search engine settings |
| `config/magnitude*.json` | Magnitude GPU/device configs (one per container) |
| `models/models.ini` | llama.cpp model presets |
| `Dockerfile.src` | Build Strata from source (CUDA 13) |
| `Dockerfile.ollama` | Ollama image with Vulkan/NVIDIA ICD support |

## Environment variables

See `.env.example` for the full list. The important ones:

- `INTERNAL_API_KEY` — shared secret used by LiteLLM, llama.cpp servers, Strata,
  Open WebUI, and open-terminal. Set a single strong value.
- `OPENROUTER_API_KEY`, `POE_API_KEY` — cloud fallbacks routed through LiteLLM

## Troubleshooting

**CUDA OOM** — reduce `moe-cache-mib` in `models/models.ini`, or lower
`ctx-size`. Check `docker compose logs llama-cpp`.

**Slow generation** — MoE models need ~26 GB+ system RAM and fast (NVMe) model
storage. Verify the model is fully loaded (`n_gpu_layers = 99`).

**Model not loading** — confirm the GGUF exists in `models/` and the path in
`models/models.ini` matches. Restart with `docker compose restart llama-cpp`.

**Port already in use** — change the host port via the env vars above
(`LLAMA_CPP_PORT`, `OPEN_WEBUI_PORT`, ...).