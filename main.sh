#!/bin/bash


# LEGACY CODE
# sets up a background listener using nc on port 9000
# it can only be used over a tailscale network
#nc -lk "$(tailscale ip -4)" 9000 &
#trap "kill $!" EXIT
#the trap kills the listener as soon as the script finishes (is forcefully closed)


# an inf loop that ends when the user does a ctrl+c
listener_in_background() {
	while true; do
		#reads and saves the ping
		RECIVED=$(nc -l "$(tailscale ip -4)" 9000)
		# checks if both prisim is open and the ping is prism_open
		if [[ -n $(pgrep "prism") && "$RECIVED" == "prism_open" ]]; then
			# sends the user a notification 
			notify-send -u critical "Prism is open across multiple devices" "sent from sync-guard"
		fi
	done
}

# runs the listener in the background
listener_in_background &

LASTSENT=
STATE=
while true; do
	#reads and writes the state of prism
	if [[ -n $(pgrep "prism") ]]; then
		STATE="prism_open"
	else
		STATE="prism_close"
	fi
	#compares the states to see if anything changed
	if [[ "$STATE" != "$LASTSENT" ]]; then
		#sends the state to cloak, and only remembers if the ping was a success
		if printf '%s\n' "$STATE" | nc -w 2 cloak 9000; then
			LASTSENT=$STATE
		fi
	fi

	sleep 1





	# LEGACY CODE
	#RECIVED=$(timeout 2 nc -l "$(tailscale ip -4)" 9000)
	#if [[ -n $(pgrep "prism") ]]; then
	#	# pings cloak over tailscale ip
	#	echo "prism_open" | nc -v cloak 9000
	#	if [[ "$RECIVED" == "prism_open" ]]; then
			# puts a notification on the screen that must be manually closed
	#		notify-send -u critical "Prism is open across multiple devices" "sent from sync-guard"
			# waits till app is closed to prevent spam
	#		while [[ -n "$(pgrep prism)" && "$RECIVED" != "prism_close" ]]; do
	#			RECIVED=$(timeout 2 nc -l "$(tailscale ip -4)" 9000)				
				#if [[ "$RECIVED" == "prism_open" ]]; then
					# puts a notification on the screen that must be manually closed
				#	notify-send -u critical "Prism is open across multiple devices" "sent from sync-guard"
				#fi
	#		done
	#		echo "prism_close" | nc -v cloak 9000
			
	#	fi
	#fi
done