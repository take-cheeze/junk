#!/bin/bash
# Q4_K_M on SYCL0+SYCL1: baseline vs ngram-mod speculation, same copy-heavy prompt, temp 0.
source /opt/intel/oneapi/setvars.sh --force >/dev/null 2>&1 || true
export LD_LIBRARY_PATH=~/dev/llm/llama.cpp-qwen4/build-sycl/bin:$LD_LIBRARY_PATH
BIN=~/dev/llm/llama.cpp-qwen4/build-sycl/bin/llama-server
M=~/dev/llm/models/Qwen4-35B-A3B-GGUF/UD-Q4_K_M
D=~/dev/llm/deploy/bisect
# Prompt: a ~60-line code block, asked to reproduce it verbatim with one change.
CODE=$(python3 -c "print('\\n'.join(f'def f{i}(x):\n    return x * {i} + sum(range({i}))' for i in range(12)))")
PAYLOAD=$(python3 -c "import json,sys; code=sys.argv[1]; print(json.dumps({'messages':[{'role':'user','content':'Reproduce this code exactly, changing only the constant in f5 from 5 to 50:\n\n'+code}],'max_tokens':400,'temperature':0,'chat_template_kwargs':{'enable_thinking':False}}))" "$CODE")
run() {
  local name=$1; shift
  $BIN -m $M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf --host 127.0.0.1 --port 8093 -ngl 999 -dev SYCL0,SYCL1 -sm layer -ts 1,1 \
    -c 32768 -ctk q8_0 -ctv q8_0 -fa on -b 2048 -ub 2048 -ot per_layer_token_embd=CPU --jinja "$@" > $D/ngram-$name.log 2>&1 &
  local pid=$!
  until grep -q "listening on" $D/ngram-$name.log || ! kill -0 $pid 2>/dev/null; do sleep 5; done
  for i in 1 2; do
    curl -s -m 600 http://127.0.0.1:8093/v1/chat/completions -H 'Content-Type: application/json' -d "$PAYLOAD" | python3 -c "import json,sys; d=json.load(sys.stdin); print('$name', round(d['timings']['predicted_per_second'],2),'tok/s', 'draft_n', d['timings'].get('draft_n'), 'accepted', d['timings'].get('draft_n_accepted'))"
  done
  kill $pid 2>/dev/null; wait $pid 2>/dev/null; sleep 8
}
run baseline
run ngram-mod --spec-type ngram-mod
echo NGRAM_DONE
