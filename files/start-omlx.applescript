-- Start oMLX.app: starts the Qwen4 server through its LaunchAgent and waits until it answers.
set u to do shell script "id -u"
set lbl to "gui/" & u & "/local.omlx-server"
set healthCheck to "curl -s -m 2 http://127.0.0.1:__PORT__/health >/dev/null"
try
	do shell script healthCheck
	display notification "Already running." with title "oMLX"
	return
end try
try
	do shell script "launchctl print " & lbl & " >/dev/null 2>&1 || launchctl bootstrap gui/" & u & " \"$HOME/Library/LaunchAgents/local.omlx-server.plist\"; launchctl kickstart " & lbl
	do shell script "i=0; while [ $i -lt 60 ]; do " & healthCheck & " && exit 0; sleep 1; i=$((i+1)); done; exit 1"
	display notification "Started. Pi can use Qwen4 now." with title "oMLX"
on error
	display alert "oMLX did not start" message "Details are in the file serve.out, in your home folder under .omlx/logs." as warning
end try
