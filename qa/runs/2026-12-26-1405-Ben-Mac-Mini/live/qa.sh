# usage: qa.sh "cmd1" "cmd2" ... ; prints new [QA]/[T] log lines produced
S=/private/tmp/claude-501/s/890755976153/scratchpad
n=$(tr -d '\000' < $S/mt.log | wc -l)
printf '%s\n' "$@" > $S/mt/cmd.txt; sleep ${WAIT:-1.5}
tr -d '\000' < $S/mt.log | tail -n +$((n+1)) | grep -av "listener fired"
