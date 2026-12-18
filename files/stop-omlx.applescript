-- Stop oMLX.app: stops the Qwen4 server and frees its memory.
set u to do shell script "id -u"
try
	do shell script "launchctl kill SIGTERM gui/" & u & "/local.omlx-server 2>/dev/null; true"
	do shell script "i=0; while [ $i -lt 40 ]; do curl -s -m 2 http://127.0.0.1:__PORT__/health >/dev/null || exit 0; sleep 1; i=$((i+1)); done; exit 1"
	display notification "Stopped. Its memory is free again." with title "oMLX"
on error
	display alert "oMLX is still running" message "It did not stop within 40 seconds. Try again in a moment." as warning
end try
