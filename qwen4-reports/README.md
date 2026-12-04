# Qwen4-35B-A3B on Intel Arc Pro B60 (SYCL) and RTX 2060 (CUDA) — measurements

Model source: `unsloth/Qwen4-35B-A3B-GGUF` (Hugging Face).
Runtime: llama.cpp at upstream commit `c1ba741d4` ("add qwen4", PR #33626).
- SYCL build: `GGML_SYCL_TARGET=INTEL`, oneDNN off.
- CUDA build: same commit, `GGML_CUDA=ON`, arch 75.
- Combined build: CUDA and SYCL backends in one binary (used for the RTX 2060 + Arc experiments).

Hardware: 2x Intel Arc Pro B60 (24 GB each), 1x NVIDIA RTX 2060 (5.7 GB usable), 45 GB system RAM.

## Quants used

| Quant | Weights (file 1) | Notes |
|---|---|---|
| UD-IQ3_S | 18.3 GB | fits one B60 |
| UD-Q4_K_M | 22.1 GB + 11.5 GB n-gram table | fits one B60 at short context; both B60s for long context |

The n-gram ("engram") table is the second split file of each quant. It is loaded with `--ple` (or, for the same-table quants, the Q4_K_M file is reused) and kept in CPU RAM with `-ot per_layer_token_embd=CPU`.

For the IQ3_S long-context benchmark only, the second split file is a symlink to the Q4_K_M table file (the README says these quants share the same bundled IQ4_NL table; byte equality was not checked).

## Context limits

Found by bisection on the llama-server "fit" check, then confirmed by a successful load (server listening). "First fail" is the smallest tested value that failed.

| Configuration | Max `-c` (tokens) | First fail |
|---|---|---|
| UD-IQ3_S, SYCL0, q8_0 KV | **262,144** | 265,216 |
| UD-IQ3_S, SYCL0, `-ncmoe 20`, q8_0 KV | **510,976** | 514,048 |
| UD-IQ3_S, SYCL0, `-ncmoe 40`, q8_0 KV | **821,248** | 824,320 |
| UD-IQ3_S, SYCL0, `-ncmoe 40`, q4_0 KV | **1,048,576 (1M)** | 1M is the top of the search range; it loaded |
| UD-Q4_K_M, SYCL0, q8_0 KV, no offload | **35,840** | 39,936 |
| UD-Q4_K_M, SYCL0, `-ncmoe 8`, q8_0 KV | **177,152** | 181,248 |
| UD-Q4_K_M, SYCL0, `-ncmoe 8`, q4_0 KV | **236,544** | 240,640 |
| UD-Q4_K_M, SYCL0, `-ncmoe 16`, q8_0 KV | **322,560** | 326,656 |
| UD-Q4_K_M, SYCL0, `-ncmoe 40`, q8_0 KV | **794,624** | 797,696 |
| UD-Q4_K_M, SYCL0+SYCL1, q8_0 KV | **626,688** | 630,784 |

`-ncmoe N` keeps the MoE expert weights of the first N layers in CPU RAM, freeing VRAM for the KV cache.

Note: the first `-ncmoe 40` run (q8_0) hung on one probe (stuck at startup for ~55 min). It was killed, and the series was rerun with a 20-minute per-probe timeout. The results above are from the rerun.

## Speed

### llama-bench, UD-Q4_K_M, SYCL0+SYCL1, `-fa 1`, 512-token prompt, 128 generated tokens, 3 repetitions

| Test | tok/s |
|---|---|
| pp512 | 1174.65 ± 1.28 |
| tg128 | 58.47 ± 0.11 |

### Single-GPU Q4_K_M, SYCL0, 8K context, q8_0 KV, server, greedy, up to 384 tokens

| `-ncmoe` | Generation (tok/s, 3 prompts) |
|---|---|
| 0 | 50.97, 57.89, 57.90 |
| 16 | 30.63, 33.22, 33.01 |
| 40 | 19.05, 19.88, 19.78 |

Output quality with offload: at temperature 0 the outputs diverge from the `-ncmoe 0` run, even at 16 offloaded layers (first difference within the first 39 characters for one prompt, at character 1 for another). Both reached the same final answer on the train-catch-up problem. This looks like numeric noise from the CPU expert kernels. Three prompts is not a quality benchmark.

### Full offload on RTX 2060 vs. Arc B60 (`llama-bench`, `-ncmoe 40`, tg128)

| Backend | Generation | Prompt (pp512) |
|---|---|---|
| CUDA, RTX 2060 | 20.60 ± 0.47 tok/s | 145.59 ± 5.98 tok/s |
| SYCL, Arc B60 | 20.10 ± 0.02 tok/s | 206.23 ± 8.93 tok/s |

### RTX 2060 expert placement (CUDA, 4K context, q8_0 KV, server)

| Config | Generation (tok/s) |
|---|---|
| all experts on CPU | ~20 |
| 1 GB MoE GPU cache | ~8 (slower) |
| experts of layers 0–1 on GPU | ~21 |

The first attempt at 8K context with a 4 GB MoE cache and with experts of layers 0–5 on the GPU failed at the fit check (5.7 GB VRAM is too small). The table above is from the 4K retry.

### Speculative decoding

`ngram-mod` (UD-Q4_K_M, SYCL0+SYCL1, temperature 0, one copy-heavy prompt, two requests per server):

| Config | Request 1 | Request 2 | Drafts accepted |
|---|---|---|---|
| baseline | 45.24 tok/s | 56.38 tok/s | — |
| `ngram-mod` | 78.18 tok/s | 198.76 tok/s | 183/256, 232/256 |

The second request repeats the first prompt, so its number may be helped by warm state.

MTP draft (`--spec-type draft-mtp`, Qwen4 MTP head Q8_0, target UD-Q4_K_M on SYCL0 at 8K, no offload, one prompt, temperature 0, 384 tokens):

| Config | Generation (tok/s) | Drafts accepted |
|---|---|---|
| baseline | 54.24, 58.89 | — |
| MTP draft on RTX 2060 (CUDA0) | 60.79, 61.41 | 224/317 |
| MTP draft on second Arc card (SYCL1) | 44.01, 61.68 | 225/315 |

### Long context: 500K tokens of depth, dual B60, no offload, q8_0 KV, `llama-bench -d 500000`, 512-token prompt, 128 generated tokens, 1 repetition

| Model | Prompt (pp512 @ d500k) | Generation (tg128 @ d500k) |
|---|---|---|
| UD-Q4_K_M | 104.80 tok/s | 16.62 tok/s |
| UD-IQ3_S (table symlinked, see above) | 104.57 tok/s | 16.24 tok/s |

At 500K depth the two quants run at nearly the same speed, which suggests attention over the long KV cache dominates rather than weight size. Single runs; differences under about 3% are noise.

## Not yet checked

- Speed of the q4_0 KV configs and of `-ncmoe 40` at long context (only q8_0 at 8K was measured for offload speed).
- Expert offload combined with the 500K-depth benchmark.
- Whether upstream master (23 newer commits, none touching `ggml-sycl`) changes speed. Needs a rebuild and rerun of `llama-bench`.
- Output quality beyond a few prompts (needs a benchmark suite such as perplexity or a task set).
- The combined CUDA+SYCL build with experts split across the RTX 2060 and the Arc cards (the RTX fit tests showed the RTX card alone helps little for experts).

## Folder layout

- `scripts/` — deploy, bisection, benchmark and speculative-decoding scripts (paths relative to the original `~/dev/llm` layout).
- `logs/` — summary logs:
  - `bisect.log` (IQ3_S context), `bisect-q4.log` (Q4 context), `ctx-series.log` / `ctx-series2.log` (MoE offload on IQ3_S; the second is the rerun), `q4-moe-series.log` (Q4 offload), `q4-single-ctx.log` (Q4 single-GPU), `q4-ncmoe40-ctx.log` (Q4 full offload).
  - `bench-q4.log` (llama-bench), `moe-speed-quality.log` (offload speed and outputs), `ngram.log` (ngram-mod), `combo-mtp.log` (MTP draft placement), `rtx-fit2.log` (RTX 2060 expert placement), `deep-ctx-bench.log` and `deep-iq3.log` (500K depth).
