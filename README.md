# ai-backend

A self-hosted AI inference backend for a multi-GPU workstation. It serves local
LLMs (llama.cpp, Magnitude, optional Strata), image generation (ComfyUI), a
LiteLLM router that unifies all backends behind one OpenAI-compatible API, plus
Open WebUI, SearXNG search, and an optional web terminal.

## Hardware

The stack is tuned for three GPU cards:

| Device | GPU | VRAM | Role |
|--------|-----|------|------|
| Vulkan0 | AMD Radeon Graphics (RADV RENOIR) | 40 GB (~21 GB free) | Large-context llama.cpp (Vulkan) |
| Vulkan1 | NVIDIA GeForce RTX 3060 Laptop | 12 GB (~4.5 GB free) | CUDA llama.cpp, ComfyUI, Magnitude, Strata |
| Vulkan2 | AMD Radeon RX 590 (RADV POLARIS10) | 8 GB (~8 GB free) | Small models (iGPU Vulkan) |

## Services & ports

| Service | Port | Purpose |
|---------|------|---------|
| open-webui | `3000` | Chat UI (point it at LiteLLM) |
| litellm | `4000` | OpenAI-compatible router in front of all backends |
| magnitude | `10100` | Magnitude inference engine (CUDA, RTX 3060) |
| magnitude-vulkan | `10101` | Magnitude inference engine (CUDA + Vulkan, multi-GPU) |
| magnitude-amd | `10102` | Magnitude inference engine (RX 590 only) |
| llama-cpp | `11500` | CUDA llama.cpp server (big MoE models) |
| llama-cpp-vulkan | `11501` | Vulkan llama.cpp server (Renoir iGPU, long context) |
| llama-cpp-igpu | `11502` | Vulkan llama.cpp server (RX 590, small models) |
| strata | `11600` | Strata inference engine (optional — behind the `strata` profile) |
| comfyui | `8188` | Image generation |
| searxng-core | `8080` | Meta-search |
| open-terminal | — | Web terminal (internal only, no published port) |
| searxng-valkey | — | Valkey cache for SearXNG (internal only) |

All backend ports bind to `127.0.0.1` by default (see `LLAMA_CPP_BIND`,
`MAGNITUDE_BIND`, `STRATA_BIND` in `.env`). LiteLLM reaches them over the
Docker network, so the published ports are only needed for direct access from
the host.

Strata is disabled by default; start it with:

```bash
docker compose --profile strata up -d strata
```

## Quick start

```bash
# 1. Configure secrets — copy and fill in real values
cp env.example .env   # or edit .env directly

# 2. Put GGUF models in ./models/llama-cpp (see "Models" below)

# 3. Start everything
make up

# 4. Check health
docker compose ps
make logs
```

Open WebUI at `http://localhost:3000`. In **Admin Settings → Connections**, add
an OpenAI-compatible server pointing at `http://litellm:4000/v1` with your
`INTERNAL_API_KEY` as the API key.

## Commands

The project ships a `Makefile` that wraps common Docker Compose operations:

| Command | Description |
|---------|-------------|
| `make up` | Start all services in detached mode (`docker compose up -d`) |
| `make down` | Stop and remove all containers (`docker compose down`) |
| `make logs` | Follow live logs for the whole stack (`docker compose logs -f`) |
| `make pull` | Pull images for all services |
| `make stratamon` | Open an interactive Strata monitor inside the strata container |

Per-service variants exist for every target: `make up.litellm`,
`make logs.llama-cpp`, `make restart.comfyui`, `make down.searxng-core`, ...
You can always fall back to raw `docker compose` commands if you need finer
control.

## Models

GGUF files live in `./models/llama-cpp` (mounted read-only into the llama.cpp
servers; Strata mounts the same tree). Each model needs a section in
`models/llama-cpp/models.ini`; the section name is what clients request via
LiteLLM (`llama_cpp/<name>`, `llama_cpp_multi/<name>`, etc.).

- **MoE models** (e.g. Qwen4-35B-A3B): use `cpu-moe = true` with
  `moe-cache-mib` to keep hot experts on GPU — needs ~26 GB+ free system RAM.
- **Dense models**: set `n_gpu_layers = 99` and let them fit in VRAM.
- KV cache is quantized to `q8_0` globally to save VRAM for longer contexts.

Retired models are kept in `models/inactive/` (not mounted by default). To
bring one back, move the GGUF into `models/llama-cpp/` and add a section to
`models/llama-cpp/models.ini`.

Magnitude models live in `./models/magnitude` (mounted into the three
magnitude containers via `MAGNITUDE_CPP_MODEL_DIR`).

## Configuration files

| File | Purpose |
|------|---------|
| `compose.yaml` | The single source of truth for all services |
| `.env` | Secrets and host-specific overrides (never commit) |
| `env.example` | Template for `.env` with all supported variables |
| `config/litellm_config.yml` | Router model list; backends referenced by service name |
| `config/searxng-settings.yml` | SearXNG search engine settings |
| `config/magnitude*.json` | Magnitude GPU/device configs (one per container) |
| `models/llama-cpp/models.ini` | llama.cpp model presets |
| `docs/magnitude-multi-gpu.md` | How to run Magnitude across all three GPUs |

## Environment variables

See `env.example` for the full list. The important ones:

- `INTERNAL_API_KEY` — shared secret used by LiteLLM, llama.cpp servers,
  Magnitude, Strata, and open-terminal. Set a single strong value.
- `HF_TOKEN` — Hugging Face token, used by the llama.cpp servers to fetch
  models.
- `OPENROUTER_API_KEY`, `POE_API_KEY` — cloud fallbacks routed through LiteLLM
- `LLAMA_CPP_BIND`, `MAGNITUDE_BIND`, `STRATA_BIND` — host bind address for
  the published backend ports (default `127.0.0.1`).

## Troubleshooting

**CUDA OOM** — reduce `moe-cache-mib` in `models/llama-cpp/models.ini`, or
lower `ctx-size`. Check `docker compose logs llama-cpp`.

**Slow generation** — MoE models need ~26 GB+ system RAM and fast (NVMe) model
storage. Verify the model is fully loaded (`n_gpu_layers = 99`).

**Model not loading** — confirm the GGUF exists in `models/llama-cpp/` and the
path in `models/llama-cpp/models.ini` matches. Restart with
`docker compose restart llama-cpp`.

**Magnitude multi-GPU** — see `docs/magnitude-multi-gpu.md` for device
selection, including pinning the shared-memory iGPU by device id.

**Port already in use** — change the host port via the env vars above
(`LLAMA_CPP_PORT`, `MAGNITUDE_PORT`, `OPEN_WEBUI_PORT`, ...).