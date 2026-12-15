#!/bin/bash

nonExist=0;
get_output () 
{
path=$1;

# get type from ls output
output=$(ls -la $path 2>&1 | grep -v total | head -1);


first=${output:0:1};
target="target before setting";

echo "$(ls -la $path 2>1)";
# check for symlinks
if [[ $first == "l" ]]; then
	target=$(echo $output | rev | cut -d ' ' -f 1 | rev)
	echo "$path: symlink -> $target";
	return 0;
fi

# check for directories
if [[ $first == "d" ]]; then
	entries=$(ls -lR $path 2>&1 | grep . | grep -v total | wc -l);
	echo "$path: directory ($entries entries)";
	return 0;
fi

# check for regular files
if [[ $first == '-' ]]; then
	size=$(ls -l $path 2>&1 | cut -d ' ' -f 5);
	echo "$path: regular file ($size bytes)";
	return 0;
fi

# check for nonexisting files
output2=$(ls $path 2>&1| grep "No such file or directory" | echo $?)
if [[ $output2 == 0 ]]; then
	echo "$path: does not exist";
	(( nonExist++ ));
fi
}

for argument in $@; do get_output $argument; done
echo $nonExist;
exit $nonExist;
