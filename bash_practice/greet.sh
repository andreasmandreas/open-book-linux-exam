#!/bin/bash

# argument count check
if [ $# != 1 ]; then
	echo "Usage: ./greet.sh NAME" >&2;
	exit 1;
fi

name=$1;

echo "Hello, '$name'!";

if [ $name == "root" ]; then
	echo "Careful, you are root." >&2;
fi

exit 0;
