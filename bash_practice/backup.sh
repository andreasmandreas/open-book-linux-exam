#!/bin/bash

# check nr of arguments
if [[ $# != 2 && $# != 1 ]]; then
        echo "Usage: ./backup.sh SOURCE_DIR [DEST_DIR]" >&2;
        exit 1;
fi

source_dir=$1;

# check if source dir is a directory
if [[ ! -d $source_dir ]]; then
	echo "SOURCE_DIR must be a directory";
fi

dest_dir="/tmp/backups";
# if DEST_DIR is provided
# create if not existing
if [[ $# == 2 && ! -d $2 ]]; then
	mkdir $2;
	dest_dir=$1;
elif [[ $# == 2 ]]; then
	dest_dir=$2;
fi

if [[ $# == 1 ]]; then
	mkdir $dest_dir;
fi

# create tarball
sourceName=$(echo $source_dir | rev | cut -d '/' -f 1 | rev);
# echo "source name: $sourceName";

sourceDir=$(echo $source_dir | rev | cut --complement -d '/' -f 1| rev);
# echo "source dir: $sourceDir";

date="$(date +%Y)-$(date +%m)-$(date +%d)"
# echo $date;

tarName="$dest_dir/$sourceName-$date.tar.gz"
# echo "tarName: $tarName"

tar -czf $tarName -C $sourceDir $sourceName;
if [[ $? != 0 ]]; then
	echo "some tar error happened"
	exit 3;
fi


# test work
output=$(ls $tarName 2>&1 | grep "such file or directory");
if [[ -z $output ]]; then
	echo "tar not found";
	exit 3;
fi
