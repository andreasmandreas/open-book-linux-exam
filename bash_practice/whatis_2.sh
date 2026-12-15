#!/bin/bash
nonExist=0

for arg in $@; do
	path=$arg;


	# check for symlinks
	if [[ -L $path ]]; then
		linked=$(ls -l $path | rev | cut -d ' ' -f 1| rev);
		echo "$path: symlink -> $linked";
		continue;
	fi

	# check for directories
	if [[ -d $path ]]; then
		entries=$(ls -Rla $path | grep . | grep -v "/" | grep -v total | wc -l);
		echo "$path: directory ($entries entries)";
		continue;
	fi

	# check for regular files
	if [[ -f $path ]]; then
		size=$( stat $path | head -2 | tail -1 | cut -d ' ' -f 4);
		echo "$path: regular file ($size bytes)";
		continue;
	fi

	# check nonexisting files
        if [[ ! -e $path ]]; then
                echo "$path: does not exist";

                (( nonExist++ ));
        fi
done

exit $nonExist;
