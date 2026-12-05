# Strata engine (Niko1221/Strata) on Qwen4-35B-A3B Q4_K_M — results

Engine: built from `engine/` at commit `f73230d`, SYCL, `AOT=bmg-g21`, `-DSTRATA_GEOMETRY=q4_lite` (the Qwen4-35B-A3B shape: 2048 embedding, 40 layers, 256 experts, 512 expert FFN). Built on the host with oneAPI 2026.2. The app and signed-feed installer were not used.

Model packs: built with its `terminal/tools/qwen4_split_gguf.py` (trunk-view GGUF) and `terminal/tools/iq_pack.py --compat-bf16` (BF16 rounding of the small projections, max error 0.008). Expert cache profile: a neutral 40x256 ranking written by `scripts/make_profile40.py` (no routing trace).

Run settings: `--spec 2 --prefill auto --stream-experts --expert-cache auto`, greedy, one Arc B60, 256 generated tokens unless noted. Experts are streamed from pinned host RAM over PCIe.

## Quality

- **Short factual prompt** ("The capital of France is", greedy, 48 tokens): Strata and llama.cpp produce the same first 8 tokens (" Paris. The capital of France is not"), then diverge at token 9. Both answer correctly. Divergence is consistent with different quantized kernels and the BF16 rounding.
- **Real text** (Strata and llama.cpp docs, 8K and 100K prefix): detokenized output continues the document coherently. Checked on a sample, not on the full output.
- **Random token IDs** produced a degenerate `15 15 15 ...` loop and 96% draft acceptance. Those runs measure nothing useful and are excluded below.

No quality benchmark (perplexity or a task suite) was run.

## Speed (real text)

| Context | Prefill | Decode (tok/s) | Drafts accepted |
|---|---|---|---|
| 8K | 1,163 tok/s | 43.6 | 62 of 237 (26%) |
| 100K | 1,436 tok/s | 56.4 | 104 of 226 (46%) |

For reference, llama.cpp on the same Q4_K_M model, single B60 with all experts on CPU (no speculation): about 15–16 tok/s at 100K depth. The configs differ (speculation and expert streaming in Strata), so this is not a like-for-like comparison.

## Caveats

- The expert cache has no routing profile for this model, so placement is not tuned.
- Acceptance and decode speed depend strongly on the prompt.
- Engine source was not audited; only the setup script and the code paths used were read.

## 800K context (real text, greedy, 256 generated tokens)

- Prefill: 819,199 tokens in 1,022 s (**801 tok/s**), time to first token about 17 min.
- Decode: **41.4 tok/s**, 140 of 214 drafts accepted (65%).
- **Quality: poor.** The first ~20 tokens are fluent Markdown, then the output loops on the same table row (`| #460 | ... | Race fix |`, `#461`, `#462`, ...). Greedy decoding repeats itself at this length. It is not yet known whether the cause is the model or the engine; llama.cpp was not run at 800K.

## 790K context (real text, greedy, 256 generated tokens, 32 GB memory cap)

- Prefill: 789,999 tokens in 996 s (**793 tok/s**), time to first token about 16.6 min.
- Decode: **29.8 tok/s**, 141 of 207 drafts accepted (68%).
- Run completed (exit 0). No device loss and no OOM kill. Log: `logs/strata-790k-capped.log`.
- **Quality: poor, same as 800K.** The generated IDs repeat: the 8-token sequence `13 198 12 2972 760 878 579 1765` occurs 5 times in 256 tokens. Checked on token IDs (the pack tokenizer does not decode here), not on decoded text.
- Two earlier 790K attempts (1,048,576 max context, then 800,000) died with `level_zero backend failed with error: 20 (UR_RESULT_ERROR_DEVICE_LOST)` during prefill at `engine/sycl/src/prefill/prefill.cpp:5828`. The first attempt then hung. The host had about 25–33 GB of shmem and little free RAM at the time (kernel OOM kills of desktop processes at 18:40 and 18:44). The 32 GB cap has not been tested against the device-lost failure as a cause.
- llama.cpp could not be run at 790K: the SYCL build aborts in `ggml-sycl.cpp:4352` (`dpct::gemm_batch`, offset exceeds int range). A same-length comparison still needs a shorter context (for example about 500K).
