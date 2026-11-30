#!/bin/bash

FOLDERID="tkp5e-jzoss"
SYNCEDDEVICENAME="cloak"
COMMUNICATIONPORT=9000
PROGRAMNAME="prism"
REQUIRESETHERNET="false"

#creates and remembers a temp file to store recieved data ccacress processes
STATE_FILE=$(mktemp)
STATE_TMP="${STATE_FILE}.tmp"

# an inf loop that ends when the user does a ctrl+c
listener_in_background() {
	while true; do
		#reads and saves the ping
		RECIVED=$(nc -l "$(tailscale ip -4)" "$COMMUNICATIONPORT")
			echo "Received: $RECIVED"
		# verifiest that the ping data is valid
		if [[ "$RECIVED" == "app_open" || "$RECIVED" == "app_close" ]]; then
			# writes the ping data to a temp file for cross process storage
			printf '%s\n' "$RECIVED" > "$STATE_TMP" && mv -f -- "$STATE_TMP" "$STATE_FILE"
		fi
		# checks if both the app is open and the ping is app_open
		if [[ -n $(pgrep "$PROGRAMNAME") && "$RECIVED" == "app_open" ]]; then
			# sends the user a notification 
			notify-send -u critical "$PROGRAMNAME is open across multiple devices" "sent from sync-guard"
		fi
	done
}

# runs the listener in the background
listener_in_background &
# deletes the temp file when script is closed/killed
LISTENER_PID=$!
trap 'kill "$LISTENER_PID" 2>/dev/null; rm -f -- "$STATE_FILE" "$STATE_TMP"' EXIT

LASTSENT="app_close"
STATE="app_close"
#reads the pause state from syncthing
PAUSESTATE=$(flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDERID" paused get)
while true; do
	#checks the optinal ethernet
	if [[ "$REQUIRESETHERNET" == "true" ]] && ! nmcli -t -f TYPE,STATE device | grep -qx 'ethernet:connected'; then
		#if there is a requirement, and no ethernet, it pauses and waits a while
		echo "No ethernet found"
		PAUSESTATE="true"
		flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDERID" paused set true
		sleep 10
		continue
	fi
	#reads the other devices state from the temp file
	RECIVEDSTATE=$(<"$STATE_FILE")
	#reads and writes the state of the app
	if [[ -n $(pgrep "$PROGRAMNAME") ]]; then
		STATE="app_open"
	else
		STATE="app_close"
	fi
	# checks if conditions are correct to pause file sycning
	if [[ "$PAUSESTATE" == "false" && "$STATE" == "app_open" && "$RECIVEDSTATE" == "app_open" ]]; then
		PAUSESTATE="true"
		flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDERID" paused set true
	fi
	#checks if conditions are correct to unpause file sycning
	if [[ "$PAUSESTATE" == "true" && ( "$STATE" == "app_close" || "$RECIVEDSTATE" == "app_close" ) ]]; then
		PAUSESTATE="false"
		flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDERID" paused set false
	fi
	#compares the states to see if anything changed
	if [[ "$STATE" != "$LASTSENT" ]]; then
		#sends the state to cloak, and only remembers if the ping was a success
		if printf '%s\n' "$STATE" | nc -w 2 "$SYNCEDDEVICENAME" "$COMMUNICATIONPORT"; then
			LASTSENT=$STATE
			echo "Sent: $STATE"
		fi
	fi

	sleep 1
done