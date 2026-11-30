#!/bin/bash


FOLDERID="tkp5e-jzoss"

#creates and remembers a temp file to store recieved data ccacress processes
STATE_FILE=$(mktemp)
STATE_TMP="${STATE_FILE}.tmp"

# an inf loop that ends when the user does a ctrl+c
listener_in_background() {
	while true; do
		#reads and saves the ping
		RECIVED=$(nc -l "$(tailscale ip -4)" 9000)
		# verifiest that the ping data is valid
		if [[ "$RECIVED" == "prism_open" || "$RECIVED" == "prism_close" ]]; then
			# writes the ping data to a temp file for cross process storage
			printf '%s\n' "$RECIVED" > "$STATE_TMP" && mv -f -- "$STATE_TMP" "$STATE_FILE"
		fi
		# checks if both prisim is open and the ping is prism_open
		if [[ -n $(pgrep "prism") && "$RECIVED" == "prism_open" ]]; then
			# sends the user a notification 
			notify-send -u critical "Prism is open across multiple devices" "sent from sync-guard"
		fi
	done
}

# runs the listener in the background
listener_in_background &
# deletes the temp file when script is closed/killed
LISTENER_PID=$!
trap 'kill "$LISTENER_PID" 2>/dev/null; rm -f -- "$STATE_FILE" "$STATE_TMP"' EXIT

LASTSENT="prism_close"
STATE="prism_close"
#reads the pause state from syncthing
PAUSESTATE=$(flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDERID" paused get)
while true; do
#reads the other devices state from the temp file
	RECIVEDSTATE=$(<"$STATE_FILE")
	#reads and writes the state of prism
	if [[ -n $(pgrep "prism") ]]; then
		STATE="prism_open"
	else
		STATE="prism_close"
	fi
	# checks if conditions are correct to pause file sycning
	if [[ "$PAUSESTATE" == "false" && "$STATE" == "prism_open" && "$RECIVEDSTATE" == "prism_open" ]]; then
		PAUSESTATE="true"
		flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDERID" paused set true
	fi
	#checks if conditions are correct to unpause file sycning
	if [[ "$PAUSESTATE" == "true" && ( "$STATE" == "prism_close" || "$RECIVEDSTATE" == "prism_close" ) ]]; then
		PAUSESTATE="false"
		flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDERID" paused set false
	fi
	#compares the states to see if anything changed
	if [[ "$STATE" != "$LASTSENT" ]]; then
		#sends the state to cloak, and only remembers if the ping was a success
		if printf '%s\n' "$STATE" | nc -w 2 cloak 9000; then
			LASTSENT=$STATE
		fi
	fi

	sleep 1
done