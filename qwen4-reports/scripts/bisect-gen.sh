#!/bin/bash
# usage: bisect-gen.sh NAME DEVS "EXTRA_ARGS" MODEL_FILE [PLE_FILE] ; prints max_ok for -c
NAME=$1; DEVS=$2; EXTRA=$3; MODEL=$4; PLE=$5
source /opt/intel/oneapi/setvars.sh --force >/dev/null 2>&1 || true
export LD_LIBRARY_PATH=~/dev/llm/llama.cpp-qwen4/build-sycl/bin:$LD_LIBRARY_PATH
BIN=~/dev/llm/llama.cpp-qwen4/build-sycl/bin/llama-server
D=~/dev/llm/deploy/bisect
PLEARG=""; [ -n "$PLE" ] && PLEARG="--ple $PLE"
probe() {
  local c=$1 log=$D/$NAME-probe-$1.log
  $BIN -m $MODEL $PLEARG --host 127.0.0.1 --port 8092 -ngl 999 -dev $DEVS -c $c -fa on -b 2048 -ub 2048 \
    $EXTRA --jinja > "$log" 2>&1 &
  local pid=$! res="" t0=$SECONDS
  while true; do
    if grep -q "fit params to free device memory" "$log"; then res=FAIL; break; fi
    if grep -q "listening on" "$log"; then res=OK; break; fi
    if ! kill -0 $pid 2>/dev/null; then res=FAIL; break; fi
    if (( SECONDS - t0 > 1200 )); then res=TIMEOUT; break; fi
    sleep 5
  done
  kill $pid 2>/dev/null; wait $pid 2>/dev/null; sleep 8
  echo "probe $c $res"
}
lo=262144; hi=1048576
r=$(probe $hi); echo "$r"
if [[ "$r" == *TIMEOUT ]]; then echo "$NAME ABORTED_TIMEOUT"; exit 1; fi
if [[ "$r" == *OK ]]; then echo "$NAME BISECT_DONE max_ok=$hi"; exit 0; fi
while (( hi - lo > 4096 )); do
  mid=$(( (lo + hi) / 2 / 1024 * 1024 ))
  r=$(probe $mid); echo "$r"
  if [[ "$r" == *TIMEOUT ]]; then echo "$NAME ABORTED_TIMEOUT"; exit 1; fi
  if [[ "$r" == *OK ]]; then lo=$mid; else hi=$mid; fi
done
echo "$NAME BISECT_DONE max_ok=$lo first_fail=$hi"
