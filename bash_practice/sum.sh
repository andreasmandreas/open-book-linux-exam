#!/bin/bash

if [ $# == 0 ]; then
	echo "Usage: ./sum.sh [integer] [integer] ..." >&2;
	exit 1;
fi

sum=0;

for arg in "$@";
	do sum=$(( $sum + $arg ));
done

average=$(( $sum / $# ));

echo "Sum: $sum";
echo "Average: $average";
exit 0;
