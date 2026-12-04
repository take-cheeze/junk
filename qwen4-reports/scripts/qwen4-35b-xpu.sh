#!/bin/bash
# Qwen4-35B-A3B UD-Q4_K_M on both Intel Arc B60 (SYCL0+SYCL1), layer split.
# Needs llama.cpp PR #33626 (qwen4), built at llama.cpp-qwen4/build-sycl.
# The quant's second split file carries the n-gram (engram) table; it is kept on CPU via -ot.
source /opt/intel/oneapi/setvars.sh --force >/dev/null 2>&1 || true
export LD_LIBRARY_PATH=~/dev/llm/llama.cpp-qwen4/build-sycl/bin:$LD_LIBRARY_PATH
BIN=~/dev/llm/llama.cpp-qwen4/build-sycl/bin/llama-server
M=~/dev/llm/models/Qwen4-35B-A3B-GGUF/UD-Q4_K_M
exec $BIN -m $M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf --host 0.0.0.0 --port 8080 \
  -ngl 999 -dev SYCL0,SYCL1 -sm layer -ts 1,1 -c 32768 -fa on -b 2048 -ub 2048 \
  -ot per_layer_token_embd=CPU --jinja \
  --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0
