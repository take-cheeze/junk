# Qwen4-35B-A3B on Intel Arc Pro B60 (SYCL) — measurements

Model source: `unsloth/Qwen4-35B-A3B-GGUF` (Hugging Face).
Runtime: llama.cpp at upstream commit `c1ba741d4` ("add qwen4", PR #33626), built with SYCL (`GGML_SYCL_TARGET=INTEL`, oneDNN off).
Hardware: 2x Intel Arc Pro B60 (24 GB each), 45 GB system RAM.

## Quants used

| Quant | Weights (file 1) | Notes |
|---|---|---|
| UD-IQ3_S | 18.3 GB | fits one GPU |
| UD-Q4_K_M | 22.1 GB + 11.5 GB n-gram table | needs both GPUs |

The n-gram ("engram") table is the second split file of each quant. It is loaded with `--ple`, and kept in CPU RAM with `-ot per_layer_token_embd=CPU`.

## Context limits (KV cache q8_0 unless noted)

Found by bisection on the llama-server "fit" check, then confirmed by a successful load.

| Configuration | Max `-c` (tokens) | First failing probe |
|---|---|---|
| UD-IQ3_S, SYCL0 only | **262,144** | 265,216 |
| UD-IQ3_S, SYCL0 only, `-ncmoe 20` | **510,976** | 514,048 |
| UD-Q4_K_M, SYCL0+SYCL1 (layer split) | **626,688** | 630,784 |

1,048,576 (1M) fails in every single-GPU config tested. Higher `-ncmoe` values and q4_0 KV are still being measured (see Pending).

## Speed

`llama-bench`, UD-Q4_K_M, SYCL0+SYCL1, `-fa 1`, 512-token prompt, 128 generated tokens, 3 repetitions:

| Test | tok/s |
|---|---|
| pp512 | 1174.65 ± 1.28 |
| tg128 | 58.47 ± 0.11 |

A short chat request on UD-IQ3_S (single GPU, server) gave ~27 tok/s. That is not a `llama-bench` run, so it is not directly comparable.

## Pending (updated when finished)

- UD-IQ3_S `-ncmoe 40` with q8_0 KV: context limit.
- UD-IQ3_S `-ncmoe 40` with q4_0 KV: context limit.
- Speed of `--spec-type ngram-mod` vs. baseline on UD-Q4_K_M (same copy-heavy prompt, temperature 0).

## Not yet checked

- Whether upstream master (23 newer commits, none touching `ggml-sycl`) changes speed. Needs a rebuild and rerun of `llama-bench`.

## Folder layout

- `scripts/` — the deploy and bisection scripts used (paths are relative to the original `~/dev/llm` layout).
- `logs/` — summary logs: `bisect.log` (IQ3_S), `bisect-q4.log` (Q4), `ctx-series.log` (MoE offload), `bench-q4.log` (llama-bench).
