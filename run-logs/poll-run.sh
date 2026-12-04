#!/bin/bash
# Poll GitHub Actions run 46598234627 every 30s up to 20 minutes.
set -u
TOKEN=$(cat /home/user/.gh-maclab-token)
REPO=trash-nature-mutt/mac-test
RID=46598234627
API=https://api.github.com/repos/$REPO/actions/runs/$RID
OUT=/home/user/.maclab/run-logs/scenario-status.txt
AUTH="Authorization: Bearer $TOKEN"

MAX=40          # 40 * 30s = 20 min
SLEEP=30

prev_sig=""

for i in $(seq 1 $MAX); do
  now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  run=$(curl -s -H "$AUTH" -H "Accept: application/vnd.github+json" "$API")
  st=$(printf '%s' "$run" | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{const j=JSON.parse(s);console.log(`${j.status}|${j.conclusion}|${j.updated_at}`)}catch(e){console.log("PARSE_ERR")}})')
  jobs=$(curl -s -H "$AUTH" -H "Accept: application/vnd.github+json" "$API/jobs" -o /tmp/jobs.json -w "%{http_code}")

  # Build a signature of job/step states so we only append changed lines
  sig=$(node -e '
    const fs=require("fs");
    try{
      const j=JSON.parse(fs.readFileSync("/tmp/jobs.json","utf8"));
      const jobs=(j.jobs||[]).map(job=>`${job.name}:${job.status}:${job.conclusion}`+
        (job.steps||[]).map(s=>`[${s.number}.${s.name.replace(/\n/g," ")}=${s.status}/${s.conclusion}]`).join(""));
      console.log(jobs.join(" || "));
    }catch(e){console.log("PARSE_ERR")}
  ')

  echo "=== poll #$i  $now  UTC" >> "$OUT"
  echo "run status/conclusion: $st" >> "$OUT"
  echo "jobs api http: $jobs" >> "$OUT"
  node -e '
    const fs=require("fs");
    try{
      const j=JSON.parse(fs.readFileSync("/tmp/jobs.json","utf8"));
      for(const job of (j.jobs||[])){
        console.log(`job: ${job.name}  status=${job.status}  conclusion=${job.conclusion}  started=${job.started_at||"-"}  completed=${job.completed_at||"-"}`);
        for(const s of (job.steps||[])){
          console.log(`   step ${s.number}  ${s.name}  ->  ${s.status}/${s.conclusion||"-"}`);
        }
      }
    }catch(e){console.log("jobs parse error: "+e.message)}
  ' >> "$OUT"

  rstat=${st%%|*}
  if [ "$rstat" = "completed" ]; then
    echo "=== run completed at $now  ($st)" >> "$OUT"
    break
  fi
  sleep $SLEEP
done
echo "POLLER_DONE final=$st" >> "$OUT"
