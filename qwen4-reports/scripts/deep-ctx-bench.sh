#!/bin/bash
# Dual Arc B60 (SYCL0+SYCL1), no expert offload, q8_0 KV, depth 500000 tokens.
source /opt/intel/oneapi/setvars.sh --force >/dev/null 2>&1 || true
export LD_LIBRARY_PATH=~/dev/llm/llama.cpp-qwen4/build-sycl/bin:$LD_LIBRARY_PATH
BENCH=~/dev/llm/llama.cpp-qwen4/build-sycl/bin/llama-bench
G=~/dev/llm/models/Qwen4-35B-A3B-GGUF
echo "== Q4_K_M"
$BENCH -m $G/UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf -dev SYCL0/SYCL1 -sm layer -ts 1/1 -ngl 999 -fa 1 \
  -ctk q8_0 -ctv q8_0 -ot per_layer_token_embd=CPU -d 500000 -p 512 -n 128 -r 1 -o md 2>&1 | grep -E "^\|.*(pp|tg)|error|failed|out of memory"
echo "== UD-IQ3_S"
$BENCH -m $G/UD-IQ3_S/Qwen4-35B-A3B-UD-IQ3_S-00001-of-00002.gguf -dev SYCL0/SYCL1 -sm layer -ts 1/1 -ngl 999 -fa 1 \
  -ctk q8_0 -ctv q8_0 -ot per_layer_token_embd=CPU -d 500000 -p 512 -n 128 -r 1 -o md 2>&1 | grep -E "^\|.*(pp|tg)|error|failed|out of memory"
echo DEEP_DONE
