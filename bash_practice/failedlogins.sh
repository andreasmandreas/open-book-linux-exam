#!/bin/bash

limit=5;

if [[ $# == 3  && $1 = "-n" ]]; then
	if [[ $2 =~ ^\d+$ ]]; then
		limit=$2;
	else
		echo "limit must be numerical";
	fi
fi


if [[ $# != 3 && $# != 1 ]]; then
	echo "Usage";
fi

if [[ $# == 3 ]]; then
	logfile=$3;
else
	logfile=$1;
fi

# get ip addresses

# echo "logfile: $logfile";
ips=$(cat $logfile | grep "Failed password" | rev | cut -d ' ' -f 4 | rev | sort -n | uniq -c | sort -rn);
# echo "ips got";
# echo $ips;

# failed lines
failLogs=$(cat $logfile | grep "Failed password");

while IFS= read -r line; do
	echo $line;
done <<< "$ips";
