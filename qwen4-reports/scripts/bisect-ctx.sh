#!/bin/bash
# Bisect max -c for Qwen4 UD-IQ3_S on SYCL0 (q8_0 KV). Probe = start server, classify, stop.
source /opt/intel/oneapi/setvars.sh --force >/dev/null 2>&1 || true
export LD_LIBRARY_PATH=~/dev/llm/llama.cpp-qwen4/build-sycl/bin:$LD_LIBRARY_PATH
BIN=~/dev/llm/llama.cpp-qwen4/build-sycl/bin/llama-server
M=~/dev/llm/models/Qwen4-35B-A3B-GGUF
D=~/dev/llm/deploy/bisect
probe() {
  local c=$1 log=$D/probe-$1.log
  $BIN -m $M/UD-IQ3_S/Qwen4-35B-A3B-UD-IQ3_S-00001-of-00002.gguf --ple $M/UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00002-of-00002.gguf \
    --host 127.0.0.1 --port 8090 -ngl 999 -dev SYCL0 -c $c -ctk q8_0 -ctv q8_0 -fa on -b 2048 -ub 2048 \
    -ot per_layer_token_embd=CPU --jinja > "$log" 2>&1 &
  local pid=$! res=""
  while true; do
    if grep -q "fit params to free device memory" "$log"; then res=FAIL; break; fi
    if grep -q "listening on" "$log"; then res=OK; break; fi
    if ! kill -0 $pid 2>/dev/null; then res=FAIL; break; fi
    sleep 5
  done
  kill $pid 2>/dev/null; wait $pid 2>/dev/null; sleep 8
  echo "$c $res"
}
lo=262144; hi=1048576
while (( hi - lo > 4096 )); do
  mid=$(( (lo + hi) / 2 / 1024 * 1024 ))
  r=$(probe $mid)
  echo "probe $r" 
  if [[ "$r" == *OK ]]; then lo=$mid; else hi=$mid; fi
done
echo "BISECT_DONE max_ok=$lo first_fail=$hi"
