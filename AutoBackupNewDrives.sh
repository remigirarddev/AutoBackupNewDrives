#!/bin/sh

# AutoBackupNewDrives.sh
# take one parameter : $1 destination

# detect new local volumes mounted
# transfer the new volumes to destination
# then compare with checksum volume source and destination

echo "start AutoBackupNewDrives.sh"
IFS="$(printf '\n\t')"

# parameters
destinationList=$1
ignoreList=`ls /Volumes/`
logs=~/LOG
loopDuration=0.5

# process vars
declare -a destinationArray=()
declare -a ignoreArray=()
logcount=0
newLog=true
startedDetectingVolumes=false
points=""

# create log folder and declare log function
mkdir -p $logs
logscript=$logs/logscriptAutoBackupNewDrives.log
function logger {
    # tee displays in logscript AND in terminal
    echo "`date +%F"_"%H:%M:%S` $1 $2" | tee -a $logscript
    # refresh last line
    newLog=true
}

logger INFO "###################################################"
logger INFO "Welcome to AutoBackupNewDrives"
logger INFO "Version 1.0 - TSF - Remi Girard"
logger INFO "###################################################"

# clear the last line in Terminal
function clearLastLine {
        tput cuu 1 && tput el
}

# take two parameters: $1 volume source, $2 destination
# transfer source in destination folder
# verify the backup with rsync checksum
function transfer {
    destinationFolder="$1_`date +%F"_"%H:%M:%S`"
    source=/Volumes/$1/
    destination=$2/$destinationFolder

    # rsync create the destination folder and copy
    # -a -rlptgoD, -v verbose,
    # -r recursive, -l copy symlinks, -p preserve permissions, -t preserve times,
    # -g preserve group, -o preserve owner (root only), -D preserve devices (root only),
    # --partial keep partial copied files, --stats display stats, --progress display progress,
    # --exclude '*.*' exclude files
    logger INFO "Start rsync with source:$source -- destination:$destination"
    rsync -av --partial --stats --progress \
    --exclude '.DS_Store*' --exclude '.Trashes*' --exclude '.fseventsd*' --exclude '.Spotlight*' \
    $source $destination > $logs/$destinationFolder

    # catch rsync errors
    if [ "$?" -eq "0" ]
    then
        logger INFO "rsync $source done with sucess"
    else
        logger ERROR "Error while running rsync with code: $?"
        logger ERROR "Read rsync manual for more information: man rsync"
        logger ERROR "Not transfered or partial transfered: $source"
    fi

    # try a rsync without transfer to compare source and destination
    # -c checksum to compare before transfer, -n don't transfer
    doChecksum=$(rsync -avnc --stats \
    --exclude '.DS_Store*' --exclude '.Trashes*' --exclude '.fseventsd*' --exclude '.Spotlight*' \
    $source $destination | grep -i "Number of files transferred" | awk -F ": " '{print $2}')

    logger INFO "Number of different files: $doChecksum"

    # if number of difference equal zero
    if [ "$doChecksum" != "0" ]
    then
        logger ERROR "Checksum verification report differences between source and destination"
        logger ERROR "Not transfered or partial transfered: $source"
    else
        logger INFO "Checksum success"
        logger INFO "Source: $source"
        logger INFO "... has been successfully compared to ..."
        logger INFO "Destination: $destination"
    fi

}


# send lists to arrays
for item in $destinationList
do
	logger INFO "Destination : $item"
	destinationArray=("${destinationArray[@]}" "$item")
done

for item in $ignoreList
do
    logger INFO "Ignored volume : $item"
    ignoreArray=("${ignoreArray[@]}" "$item")
done



# START infinite loop
while true
do
    # detect actual mounted volumes
	volumeList=`ls /Volumes/`
	declare -a volumeArray=()
	for item in $volumeList
	do
		volumeArray=("${volumeArray[@]}" "$item")
	done	

    # log actual volume and ignored arrays
    # arrayToLog=${volumeArray[@]}
    # logger TEST "actual volumeArray : $arrayToLog"
    # arrayToLog=${ignoreArray[@]}
    # logger TEST "actual ignoreVolumes : $arrayToLog"

    # delete ignored volumes from actual mounted volumes 
	for i in "${!volumeArray[@]}"
	do
		for ignored in "${ignoreArray[@]}"
		do
			if [[ ${volumeArray[i]} == $ignored ]]
			then
				unset 'volumeArray[i]'
			fi
		done
	done

    
    # if no new volume are detected
    if [[ "${!volumeArray[@]}" == "" ]]
    then
        # log just one line of log when the detection start
        if [ $startedDetectingVolumes == false ]
        then
            logger INFO "Volume detection started"
        fi
        startedDetectingVolumes=true

        # points animation while waiting new volumes
        points="$points."
        ((logcount++))
        if [ $logcount -gt 3 ]
        then
            logcount=0
            points=""
        fi
        if [ $newLog == false ]
        then
            clearLastLine
        fi
        echo "`date +%F"_"%H:%M:%S` INFO Waiting new volume $points"
        newLog=false
    fi
    

    # copy volumes detected to destinations
    for i in "${!volumeArray[@]}"
    do
        logger INFO "Volume detected: ${volumeArray[i]}"

		for item in $destinationList
		do
            sleep 1
            # transfer function: $1 source, $2 destination
			transfer ${volumeArray[i]} $item
            # add source volume to ignored volumes array and log the new array
            ignoreArray=("${ignoreArray[@]}" "${volumeArray[i]}")
            arrayToLog=${ignoreArray[@]}
            logger INFO "New ignoreVolumes : $arrayToLog"
            startedDetectingVolumes=false
		done
        
	done
	sleep $loopDuration
done
# END infinite loop
