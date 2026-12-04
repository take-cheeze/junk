#!/bin/bash
# Waits for the context bisection to finish, then benchmarks Qwen4 UD-Q4_K_M split across SYCL0+SYCL1.
until grep -q BISECT_DONE ~/dev/llm/deploy/bisect/bisect.log; do sleep 20; done
source /opt/intel/oneapi/setvars.sh --force >/dev/null 2>&1
export LD_LIBRARY_PATH=~/dev/llm/llama.cpp-qwen4/build-sycl/bin:$LD_LIBRARY_PATH
M=~/dev/llm/models/Qwen4-35B-A3B-GGUF/UD-Q4_K_M
~/dev/llm/llama.cpp-qwen4/build-sycl/bin/llama-bench -m $M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf \
  -dev SYCL0/SYCL1 -sm layer -ts 1/1 -ngl 999 -fa 1 -p 512 -n 128 -r 3 -o md
echo BENCH_Q4_DONE
