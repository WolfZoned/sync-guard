#!/bin/bash

FOLDER_ID="tkp5e-jzoss"
SYNCED_DEVICE_NAME="cloak"
COMMUNICATION_PORT=9000
PROGRAM_NAME="prism"
REQUIRES_ETHERNET="false"

#creates and remembers a temp file to store recieved data ccacress processes
STATE_FILE=$(mktemp)
STATE_TMP="${STATE_FILE}.tmp"
RETURNED_FILE=$(mktemp)
RETURNED_TMP="${RETURNED_FILE}.tmp"

# an inf loop that ends when the user does a ctrl+c
listener_in_background() {
	while true; do
		#reads and saves the ping
		RECEIVED_MESSAGE=$(nc -l "$(tailscale ip -4)" "$COMMUNICATION_PORT")
		if [[ "$RECEIVED_MESSAGE" == "app_open" || "$RECEIVED_MESSAGE" == "app_close" ]]; then
			PREVIOUS_STATE=$(<"$STATE_FILE")
			if [[ "$RECEIVED_MESSAGE" != "$PREVIOUS_STATE" ]] && printf '%s\n' "$RECEIVED_MESSAGE" > "$STATE_TMP" && mv -f -- "$STATE_TMP" "$STATE_FILE"; then
				echo "Received: $RECEIVED_MESSAGE"
			fi
			# sends a confirmation ping to other device to tell it to stop sending data
			printf '%s_received\n' "$RECEIVED_MESSAGE" | nc -N -w 2 "$SYNCED_DEVICE_NAME" "$COMMUNICATION_PORT" >/dev/null 2>&1
		elif [[ "$RECEIVED_MESSAGE" == "app_open_received" || "$RECEIVED_MESSAGE" == "app_close_received" ]]; then
			echo "Verified: $RECEIVED_MESSAGE"
			# writes that the verification was recieved into a file so the other process can actually read it
			printf '%s\n' "$RECEIVED_MESSAGE" > "$RETURNED_TMP" && mv -f -- "$RETURNED_TMP" "$RETURNED_FILE"
		fi
	done
}

# runs the listener in the background
listener_in_background &
# deletes the temp files when script is closed/killed
LISTENER_PID=$!
trap 'kill "$LISTENER_PID" 2>/dev/null; rm -f -- "$STATE_FILE" "$STATE_TMP" "$RETURNED_FILE" "$RETURNED_TMP"' EXIT

LAST_SENT=""
PENDING_STATE=""
NOTIFICATION_SENT="false"
STATE="app_close"
#reads the pause state from syncthing
PAUSE_STATE=$(flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDER_ID" paused get)
while true; do
	#checks the optinal ethernet
	if [[ "$REQUIRES_ETHERNET" == "true" ]] && ! nmcli -t -f TYPE,STATE device | grep -qx 'ethernet:connected'; then
		#if there is a requirement, and no ethernet, it pauses and waits a while
		echo "No ethernet found"
		PAUSE_STATE="true"
		flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDER_ID" paused set true
		sleep 10
		continue
	fi
	#reads the other devices state from the temp file
	RECEIVED_STATE=$(<"$STATE_FILE")
	#reads and writes the state of the app
	if [[ -n $(pgrep "$PROGRAM_NAME") ]]; then
		STATE="app_open"
	else
		STATE="app_close"
	fi
	# checks if the app is open on both devices
	if [[ "$STATE" == "app_open" && "$RECEIVED_STATE" == "app_open" ]]; then
		if [[ "$NOTIFICATION_SENT" == "false" ]]; then
		# if nothing has been sent, sends a notification
			notify-send -u critical "$PROGRAM_NAME is open across multiple devices" "sent from sync-guard"
			NOTIFICATION_SENT="true"
		fi
	else
		NOTIFICATION_SENT="false"
	fi
	# checks if conditions are correct to pause file sycning
	if [[ "$PAUSE_STATE" == "false" && "$STATE" == "app_open" && "$RECEIVED_STATE" == "app_open" ]]; then
		PAUSE_STATE="true"
		# has to run the command through flatpak to pause/unpause
		flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDER_ID" paused set true
	fi
	#checks if conditions are correct to unpause file sycning
	if [[ "$PAUSE_STATE" == "true" && ( "$STATE" == "app_close" || "$RECEIVED_STATE" == "app_close" ) ]]; then
		PAUSE_STATE="false"
		# has to run the command through flatpak to pause/unpause
		flatpak run --command=syncthing com.github.zocker_160.SyncThingy cli config folders "$FOLDER_ID" paused set false
	fi
	#reads the confirmation sent from the other process (if it was sent/written)
	RECEIVED_CONFIRMATION=$(<"$RETURNED_FILE")
	if [[ -n "$PENDING_STATE" && "$RECEIVED_CONFIRMATION" == "${PENDING_STATE}_received" ]]; then
		LAST_SENT=$PENDING_STATE
		echo "Sent: $LAST_SENT"
		PENDING_STATE=""
	fi
		# Keep sending only the current state until the other computer confirms it.
	if [[ -n "$PENDING_STATE" && "$STATE" != "$PENDING_STATE" ]]; then
	# makes it stop sending the pings
		PENDING_STATE=$STATE
		# erases the file
			: > "$RETURNED_FILE"
		echo "Sending: $PENDING_STATE"
	elif [[ -z "$PENDING_STATE" && "$STATE" != "$LAST_SENT" ]]; then
	# makes it stop sending the pings
		PENDING_STATE=$STATE
		# erases the file
			: > "$RETURNED_FILE"
		echo "Sending: $PENDING_STATE"
	fi
	if [[ -n "$PENDING_STATE" ]]; then
	# if the state is still pending, it sends the ping again (or for the first time too)
			printf '%s\n' "$PENDING_STATE" | nc -N -w 2 "$SYNCED_DEVICE_NAME" "$COMMUNICATION_PORT" >/dev/null 2>&1
	fi

	# keeps my pc/laptop from dying
	sleep 1
done

