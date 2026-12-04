#!/bin/bash
# Single RTX 2060 (CUDA0), Q4_K_M, 8K ctx, q8_0 KV: expert placement speed tests.
export LD_LIBRARY_PATH=~/dev/llm/llama.cpp-qwen4/build-cuda/bin:$LD_LIBRARY_PATH
BIN=~/dev/llm/llama.cpp-qwen4/build-cuda/bin/llama-server
M=~/dev/llm/models/Qwen4-35B-A3B-GGUF/UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf
D=~/dev/llm/deploy/bisect/rtx; mkdir -p $D
P='Write a Python function that checks whether a string is a palindrome, ignoring case and non-alphanumeric characters. Include two test cases.'
run() {
  local name=$1; shift
  $BIN -m $M --host 127.0.0.1 --port 8097 -ngl 999 -c 4096 -ctk q8_0 -ctv q8_0 -fa on -b 2048 -ub 2048 -ot per_layer_token_embd=CPU --jinja "$@" > $D/$name.log 2>&1 &
  local pid=$! t0=$SECONDS res=""
  until grep -q "listening on" $D/$name.log || ! kill -0 $pid 2>/dev/null || (( SECONDS - t0 > 1500 )); do sleep 5; done
  if grep -q "listening on" $D/$name.log; then
    for i in 1 2; do
      PAY=$(python3 -c "import json,sys; print(json.dumps({'messages':[{'role':'user','content':sys.argv[1]}],'max_tokens':384,'temperature':0,'chat_template_kwargs':{'enable_thinking':False}}))" "$P")
      curl -s -m 900 http://127.0.0.1:8097/v1/chat/completions -H 'Content-Type: application/json' -d "$PAY" | python3 -c "import json,sys; d=json.load(sys.stdin); t=d.get('timings',{}); print('$name', round(t.get('predicted_per_second',0),2),'tok/s', d.get('error',''))"
    done
  else
    echo "$name FAILED: $(grep -m1 -i -E 'out of memory|failed|error' $D/$name.log)"
  fi
  kill $pid 2>/dev/null; wait $pid 2>/dev/null; sleep 8
}
run C-ncmoe40-nocache -ncmoe 40
run A-cache1g -ncmoe 40 --moe-cache-mib 1000
run B-layers0-1-gpu -ncmoe 0 -ot 'blk\.[0-1]\.ffn_.*_exps=CUDA0' -ot 'ffn_.*_exps=CPU'
echo RTX_DONE
