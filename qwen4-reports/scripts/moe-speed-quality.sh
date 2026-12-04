#!/bin/bash
# Single-GPU Q4_K_M, 8K ctx, q8_0 KV: speed + greedy outputs for -ncmoe 0 / 16 / 40.
source /opt/intel/oneapi/setvars.sh --force >/dev/null 2>&1 || true
export LD_LIBRARY_PATH=~/dev/llm/llama.cpp-qwen4/build-sycl/bin:$LD_LIBRARY_PATH
BIN=~/dev/llm/llama.cpp-qwen4/build-sycl/bin/llama-server
M=~/dev/llm/models/Qwen4-35B-A3B-GGUF/UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf
D=~/dev/llm/deploy/bisect/moe-out; mkdir -p $D
P1='Explain how a hash map handles collisions, in about 150 words.'
P2='Write a Python function that checks whether a string is a palindrome, ignoring case and non-alphanumeric characters. Include two test cases.'
P3='A train leaves at 3pm going 60 km/h. Another leaves the same station at 4pm going 80 km/h in the same direction. When does the second catch up? Show the working briefly.'
for n in 0 16 40; do
  $BIN -m $M --host 127.0.0.1 --port 8096 -ngl 999 -dev SYCL0 -c 8192 -ctk q8_0 -ctv q8_0 -fa on -b 2048 -ub 2048 -ncmoe $n -ot per_layer_token_embd=CPU --jinja > $D/server-ncmoe$n.log 2>&1 &
  pid=$!
  until grep -q "listening on" $D/server-ncmoe$n.log || ! kill -0 $pid 2>/dev/null; do sleep 5; done
  i=0
  for P in "$P1" "$P2" "$P3"; do i=$((i+1))
    PAY=$(python3 -c "import json,sys; print(json.dumps({'messages':[{'role':'user','content':sys.argv[1]}],'max_tokens':384,'temperature':0,'chat_template_kwargs':{'enable_thinking':False}}))" "$P")
    curl -s -m 900 http://127.0.0.1:8096/v1/chat/completions -H 'Content-Type: application/json' -d "$PAY" > $D/ncmoe$n-p$i.json
    python3 -c "import json,sys; d=json.load(open(sys.argv[1])); t=d['timings']; print('ncmoe=$n p$i', round(t['predicted_per_second'],2),'tok/s', t['predicted_n'],'tokens')" $D/ncmoe$n-p$i.json
  done
  kill $pid; wait $pid 2>/dev/null; sleep 8
done
echo SPEED_DONE
