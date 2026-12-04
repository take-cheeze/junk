#!/bin/bash
# Target Q4_K_M on Arc (SYCL0), no expert offload, 8K ctx. Compare speculation placement.
source /opt/intel/oneapi/setvars.sh --force >/dev/null 2>&1 || true
export LD_LIBRARY_PATH=~/dev/llm/llama.cpp-qwen4/build-combo/bin:$LD_LIBRARY_PATH
BIN=~/dev/llm/llama.cpp-qwen4/build-combo/bin/llama-server
M=~/dev/llm/models/Qwen4-35B-A3B-GGUF/UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf
MTP=~/dev/llm/models/Qwen4-35B-A3B-GGUF/MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf
D=~/dev/llm/deploy/bisect/combo; mkdir -p $D
P='Write a Python function that checks whether a string is a palindrome, ignoring case and non-alphanumeric characters. Include two test cases.'
run() {
  local name=$1; shift
  $BIN -m $M --host 127.0.0.1 --port 8098 -dev SYCL0 -ngl 999 -c 8192 -ctk q8_0 -ctv q8_0 -fa on -b 2048 -ub 2048 -ot per_layer_token_embd=CPU --jinja "$@" > $D/$name.log 2>&1 &
  local pid=$! t0=$SECONDS
  until grep -q "listening on" $D/$name.log || ! kill -0 $pid 2>/dev/null || (( SECONDS - t0 > 1500 )); do sleep 5; done
  if grep -q "listening on" $D/$name.log; then
    for i in 1 2; do
      PAY=$(python3 -c "import json,sys; print(json.dumps({'messages':[{'role':'user','content':sys.argv[1]}],'max_tokens':384,'temperature':0,'chat_template_kwargs':{'enable_thinking':False}}))" "$P")
      curl -s -m 900 http://127.0.0.1:8098/v1/chat/completions -H 'Content-Type: application/json' -d "$PAY" | python3 -c "import json,sys; d=json.load(sys.stdin); t=d.get('timings',{}); print('$name', round(t.get('predicted_per_second',0),2),'tok/s', 'draft_n', t.get('draft_n'), 'accepted', t.get('draft_n_accepted'), d.get('error',''))"
    done
  else
    echo "$name FAILED: $(grep -m1 -i -E 'out of memory|failed|error' $D/$name.log)"
  fi
  kill $pid 2>/dev/null; wait $pid 2>/dev/null; sleep 8
}
run baseline
run mtp-draft-rtx2060 --spec-type draft-mtp -md $MTP --spec-draft-n-max 2 -devd CUDA0
run mtp-draft-arc-sycl1 --spec-type draft-mtp -md $MTP --spec-draft-n-max 2 -devd SYCL1
echo COMBO_MTP_DONE
