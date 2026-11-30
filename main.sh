#!/bin/bash


# LEGACY CODE
# sets up a background listener using nc on port 9000
# it can only be used over a tailscale network
#nc -lk "$(tailscale ip -4)" 9000 &
#trap "kill $!" EXIT
#the trap kills the listener as soon as the script finishes (is forcefully closed)


# an inf loop that ends when the user does a ctrl+c
while true; do
	RECIVED=$(timeout 2 nc -l "$(tailscale ip -4)" 9000)
	if [[ -n $(pgrep "prism") ]]; then
		# pings cloak over tailscale ip
		echo "prism_open" | nc -v cloak 9000
		if [[ "$RECIVED" == "prism_open" ]]; then
			# puts a notification on the screen that must be manually closed
			notify-send -u critical "Prism is open across multiple devices" "sent from sync-guard"
			# waits till app is closed to prevent spam
			while [[ -n "$(pgrep prism)" && "$RECIVED" != "prism_close" ]]; do
				RECIVED=$(timeout 2 nc -l "$(tailscale ip -4)" 9000)				
				#if [[ "$RECIVED" == "prism_open" ]]; then
					# puts a notification on the screen that must be manually closed
				#	notify-send -u critical "Prism is open across multiple devices" "sent from sync-guard"
				#fi
			done
			echo "prism_close" | nc -v cloak 9000
			
		fi
	fi
done