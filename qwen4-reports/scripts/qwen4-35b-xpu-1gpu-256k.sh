#!/bin/bash
# Qwen4-35B-A3B UD-IQ3_S (~18 GB weights) on a single Intel Arc B60 (SYCL0), 256K context.
# Needs llama.cpp PR #33626 (qwen4), built at llama.cpp-qwen4/build-sycl.
# The n-gram (engram) table is kept on CPU; it is loaded via --ple from the Q4_K_M download's
# second split (same IQ4_NL table is shared by UD-IQ3_S).
source /opt/intel/oneapi/setvars.sh --force >/dev/null 2>&1 || true
export LD_LIBRARY_PATH=~/dev/llm/llama.cpp-qwen4/build-sycl/bin:$LD_LIBRARY_PATH
BIN=~/dev/llm/llama.cpp-qwen4/build-sycl/bin/llama-server
M=~/dev/llm/models/Qwen4-35B-A3B-GGUF
exec $BIN -m $M/UD-IQ3_S/Qwen4-35B-A3B-UD-IQ3_S-00001-of-00002.gguf \
  --ple $M/UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00002-of-00002.gguf \
  --host 0.0.0.0 --port 8080 \
  -ngl 999 -dev SYCL0 -c 262144 -ctk q8_0 -ctv q8_0 -fa on -b 2048 -ub 2048 \
  -ot per_layer_token_embd=CPU --jinja \
  --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0
