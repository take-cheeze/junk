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

## Context limits

Found by bisection on the llama-server "fit" check, then confirmed by a successful load (server listening). Each row is a single config; "first fail" is the smallest tested value that failed.

| Configuration | Max `-c` (tokens) | First fail |
|---|---|---|
| UD-IQ3_S, SYCL0, q8_0 KV | **262,144** | 265,216 |
| UD-IQ3_S, SYCL0, `-ncmoe 20`, q8_0 KV | **510,976** | 514,048 |
| UD-IQ3_S, SYCL0, `-ncmoe 40`, q8_0 KV | **821,248** | 824,320 |
| UD-IQ3_S, SYCL0, `-ncmoe 40`, q4_0 KV | **1,048,576 (1M)** | — (1M is the top of the search range; it loaded) |
| UD-Q4_K_M, SYCL0+SYCL1, q8_0 KV | **626,688** | 630,784 |

`-ncmoe N` keeps the MoE expert weights of the first N layers in CPU RAM, freeing VRAM for the KV cache. Moving all 40 layers' experts to CPU is what makes 1M fit on one GPU, but only with the q4_0 KV cache.

Note: the first `-ncmoe 40` run (q8_0) hung on one probe (stuck at startup for ~55 min). It was killed, and the series was rerun with a 20-minute per-probe timeout. The results above are from the rerun.

## Speed

### llama-bench (UD-Q4_K_M, SYCL0+SYCL1, `-fa 1`, 512-token prompt, 128 generated tokens, 3 repetitions)

| Test | tok/s |
|---|---|
| pp512 | 1174.65 ± 1.28 |
| tg128 | 58.47 ± 0.11 |

### Speculative decoding: `--spec-type ngram-mod` (UD-Q4_K_M, SYCL0+SYCL1, temperature 0)

Prompt: reproduce a 24-line Python block with one constant changed. One server per config, two requests each.

| Config | Request 1 | Request 2 | Drafts accepted |
|---|---|---|---|
| baseline | 45.24 tok/s | 56.38 tok/s | — |
| `ngram-mod` | 78.18 tok/s | 198.76 tok/s | 183/256, 232/256 |

Caveat: the second request repeats the first prompt, so its numbers may be helped by warm state, and the test is one copy-heavy prompt. It shows the upside on repetitive output, not typical chat.

A short chat request on UD-IQ3_S (single GPU, server) gave ~27 tok/s. That is not a `llama-bench` run, so it is not directly comparable.

## Not yet checked

- Speed of the `-ncmoe 40` and q4_0 KV configs. Expert weights on CPU will likely lower tok/s; not measured.
- Whether upstream master (23 newer commits, none touching `ggml-sycl`) changes speed. Needs a rebuild and rerun of `llama-bench`.

## Folder layout

- `scripts/` — the deploy and bisection scripts (paths relative to the original `~/dev/llm` layout).
- `logs/` — summary logs: `bisect.log` (IQ3_S), `bisect-q4.log` (Q4), `ctx-series.log` and `ctx-series2.log` (MoE offload, the second is the rerun), `bench-q4.log` (llama-bench), `ngram.log` (speculation).
