#!/bin/bash

while true; do
	if [[ -n $(pgrep "prism") ]]; then
		notify-send -u critical "Prism is open across multiple devices" "sent from sync-guard"
		while [[ -n $(pgrep "prism") ]]; do
			sleep 1
		done
	fi
	sleep 1
done