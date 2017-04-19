#!/bin/bash

# AutoBackupNewDrives.sh
# TODO destination parameters

# detect new local volumes mounted
# transfer the new volumes to destinations
# then compare with checksum volume source and destination

echo "start AutoBackupNewDrives.sh"
IFS="$(printf '\n\t')"

# parameters
destinationList=`ls -d /Users/production/Desktop/dests/*` # TODO change destinations
watchFolder="/Volumes"
ignoreList=`ls $watchFolder`
logs=~/LOG
logscript=$logs/logscriptAutoBackupNewDrives.log
loopDuration=0.5

# process vars
declare -a destinationArray=()
declare -a ignoreArray=()
logcount=0
updateThisLog=false
startedDetectingVolumes=false
points=""

# create log folder and declare log function
mkdir -p $logs
logger() {
    echo "`date +%F"_"%H:%M:%S` $1 $2" | tee -a $logscript
    # Does this line will be refreshed?
    updateThisLog=false
}

logger INFO "###################################################"
logger INFO "Welcome to AutoBackupNewDrives"
logger INFO "Version 1.0 - TSF - Remi Girard"
logger INFO "###################################################"

# clear the last line in Terminal
clearLastLine() {
        tput cuu 1 && tput el
}

# take two parameters: $1 volume source, $2 destination
# transfer source in destination folder
# verify the backup with rsync checksum
transferRsync() {
    destinationFolder="$1_`date +%F"_"%H:%M:%S`"
    sourceTransfer=$watchFolder/$1/
    destinationTransfer=$2/$destinationFolder

    # rsync create the destination folder and copy
    # -a -rlptgoD, -v verbose,
    # -r recursive, -l copy symlinks, -p preserve permissions, -t preserve times,
    # -g preserve group, -o preserve owner (root only), -D preserve devices (root only),
    # --partial keep partial copied files, --stats display stats, --progress display progress,
    # --exclude '*.*' exclude files
    logger INFO "Start rsync with source:$sourceTransfer -- destination:$destinationTransfer"
    rsync -av --partial --stats --progress \
    --exclude '.DS_Store*' --exclude '.Trashes*' --exclude '.fseventsd*' --exclude '.Spotlight*' \
    $sourceTransfer $destinationTransfer > $logs/$destinationFolder

    # catch rsync errors
    if [ "$?" -eq "0" ]
    then
        logger INFO "rsync $sourceTransfer done with sucess"
    else
        logger ERROR "Error while running rsync with code: $?"
        logger ERROR "Read rsync manual for more information: man rsync"
        logger ERROR "Not transfered or partial transfered: $sourceTransfer"
    fi

    # compare source and destination with rsync
    checksumWithRsync $sourceTransfer $destinationTransfer

}


# used by transferTeeTar to set the destinations
unpackInDestinations() {
    local currArg='' evalStr=''
    for dest
    do
        printf -v currArg '>(cd %q && tar xf -)' "$dest"
        evalStr+=" $currArg"
    done
    eval "tee $evalStr >/dev/null"
}

# take two parameters: $1 volume source, $2 name of the array destinations
# transfer source in destinations folder
# verify the backup with rsync checksum
transferTeeTar () {
    local sourceTransfer=$1
    local destinationsTransfer="$2[@]"

    declare -a destinationFolderArray=()

    for item in "${!destinationsTransfer}"
    do
        destinationFolder="$item/$sourceTransfer"_"`date +%F"_"%H:%M:%S`"
        mkdir $destinationFolder
        destinationFolderArray=("${destinationFolderArray[@]}" "$destinationFolder")
        logger INFO "Destination : $destinationFolder"
    done

    logger INFO "----    START TRANSFER    ----    START TRANSFER    ----    START TRANSFER    ----"
    cd /Volumes/ && tar cf - $sourceTransfer/ | unpackInDestinations ${destinationFolderArray[@]}
    logger INFO "----     END TRANSFER     ----     END TRANSFER     ----     END TRANSFER     ----"

    # verify destination by destination with rsync and checksum
    # TODO find a way to verify with checksum multiple destinations in the same time
    for item in ${destinationFolderArray[@]}
    do
        sourceVerif=$watchFolder/$sourceTransfer/
        destinationVerif=$item/$sourceTransfer/
        checksumWithRsync $sourceVerif $destinationVerif
    done


}

# take two parameters: $1 source, $2 destination
# try a rsync without transfer to compare source and destination
# -c checksum to compare before transfer, -n don't transfer
checksumWithRsync(){
    sourceVerif=$1
    destinationVerif=$2

    doChecksum=$(rsync -avnc --stats \
                --exclude '.DS_Store*' --exclude '.Trashes*' --exclude '.fseventsd*' --exclude '.Spotlight*' \
                $sourceVerif $destinationVerif | grep -i "Number of files transferred" | awk -F ": " '{print $2}')

    logger INFO "Number of different files: $doChecksum"

    # if number of difference equal zero
    if [ "$doChecksum" != "0" ]
    then
        logger ERROR "Checksum verification report differences between source and destination"
        logger ERROR "Not transfered or partial transfered: $sourceVerif to $destinationVerif"
    else
        logger INFO "Checksum success"
        logger INFO "Source: $sourceVerif"
        logger INFO "... has been successfully compared to ..."
        logger INFO "Destination: $destinationVerif"
    fi
}


# send destinationList to destinationArray and display the destinations
for item in $destinationList
do
	logger INFO "Destination : $item"
	destinationArray=("${destinationArray[@]}" "$item")
done

#send ignoreList to ignoreArray and display the ignored volumes
for item in $ignoreList
do
    logger INFO "Ignored volume : $item"
    ignoreArray=("${ignoreArray[@]}" "$item")
done


# START infinite loop
while true
do
    # detect actual mounted volumes and send it to the volumeArray
	volumeList=`ls $watchFolder`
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

    # log only when the detection start
    if [ $startedDetectingVolumes == false ]
    then
        logger INFO "Volume detection started"
    fi
    startedDetectingVolumes=true


    # if no new volume are detected
    if [[ "${!volumeArray[@]}" == "" ]]
    then
        # points animation while waiting new volumes
        points="$points."
        ((logcount++))
        if [ $logcount -gt 3 ]
        then
            logcount=0
            points=""
        fi
        if [ $updateThisLog == true ]
        then
            clearLastLine
        fi
        echo "`date +%F"_"%H:%M:%S` INFO Waiting new volume $points"
        updateThisLog=true
    fi
    

    # copy each volumes detected to destinations
    for i in "${!volumeArray[@]}"
    do
        logger INFO "Volume detected: ${volumeArray[i]}"
        folderSource=${volumeArray[i]}
        sleep 1

        # tar transfer source to multiple destinations and verify
        transferTeeTar $folderSource destinationArray
        # add source volume to ignored volumes array and log the new array
        ignoreArray=("${ignoreArray[@]}" "${volumeArray[i]}")
        arrayToLog=${ignoreArray[@]}
        logger INFO "New ignoreVolumes : $arrayToLog"
        startedDetectingVolumes=false

        # rsync transfer source to multiple destinations and verify
        # for item in $destinationList
        # do
        #     sleep 1
        #     # transferRsync function: $1 source, $2 destination
        #     transferRsync ${volumeArray[i]} $item
        #     # add source volume to ignored volumes array and log the new array
        #     ignoreArray=("${ignoreArray[@]}" "${volumeArray[i]}")
        #     arrayToLog=${ignoreArray[@]}
        #     logger INFO "New ignoreVolumes : $arrayToLog"
        #     startedDetectingVolumes=false
        # done

	done
	sleep $loopDuration
done
# END infinite loop
