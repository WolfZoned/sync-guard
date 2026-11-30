#!/bin/bash

# sets up a background listener using nc on port 9000
# it can only be used over a tailscale network
nc -lk "$(tailscale ip -4)" 9000 &
trap "kill $!" EXIT
#the trap kills the listener as soon as the script finishes (is forcefully closed)

# an inf loop that ends when the user does a ctrl+c
while true; do
	if [[ -n $(pgrep "prism") ]]; then
		# puts a notification on the screen that must be manually closed
		notify-send -u critical "Prism is open across multiple devices" "sent from sync-guard"
		# pings cloak over tailscale ip
		nc -zv cloak 443
		# waits till app is closed to prevent spam
		while [[ -n $(pgrep "prism") ]]; do
			sleep 1
		done
	fi
	sleep 1
done