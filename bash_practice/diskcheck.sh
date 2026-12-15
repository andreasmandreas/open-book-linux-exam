#!/bin/bash


threshold=80;

if [[ $# != 1 && $# != 0 ]]; then
	echo usage;
	exit 1;
fi

if [[ $# == 1 ]]; then
	if [[ $1 < 1 || $1 > 99 ]]; then
		echo "threshold must be between 1-99";
		exit 1;
	fi
	threshold=$1
fi

# read lines
lines=$(df -P | tail -n +2);

while IFS= read -r line; do
	#echo "$line";
	capacity=$(echo $line | cut -d ' ' -f 5);
	if [[ ${capacity%?} -ge $threshold ]]; then
		mountpoint=$(echo $line | cut -d ' ' -f 6);
		echo "WARNING: $mountpoint is at $capacity";
	fi
done <<< $lines;
