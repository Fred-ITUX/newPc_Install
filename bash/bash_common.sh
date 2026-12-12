#!/bin/bash

################################################################################################

sessionType="${XDG_SESSION_TYPE:-unknown}"

DEBUG="${DEBUG:-false}" 


################################################################################################
####                            Scripts path

LXscripts="$HOME/Nextcloud/Linux/scripts"

PYscripts="$HOME/Nextcloud/Python/scripts"


####                            Logs path

LXlogs="$HOME/Nextcloud/Linux/log"

pathStartupUpdaterClean="$LXlogs/startup_updater.log"

get_pathStartupUpdaterFull(){ echo "$LXlogs/adv_everyday/upd_"$(get_file_date)".log"; } 

pathManualUpd="$LXlogs/manual_updater.log" 

pathROOTKIT="$LXlogs/rk_scan.log"

pathCLAMSCAN="$LXlogs/clamav_scan.log"

ufw_log_check="$LXlogs/ufw_log_check.log"

repoPushLog="$LXlogs/startup_repo_push.log"

################################################################################################





################################################################################################
####                                Hardware

#### Get display info `ddcutil detect`
#### --sn -- uses `Serial number:`


#### Samsung
monitor00="H4ZN504596"

#### HP
monitor01="3CM3131PVV"

_monitorBus(){
    #### _monitorBus <edid serial>: prints the i2c bus number of the monitor with that EDID serial
    #### The bus number can change between boots, so it is read from sysfs: connector EDID -> ddc symlink -> i2c-N
    local serial="${1:-}" c d

    if [ -z "$serial" ]; then
        echo "Usage: _monitorBus <serial number>"
        return 1
    fi

    for c in /sys/class/drm/card*-*; do
        if [ -r "$c/edid" ] && grep -aq "$serial" "$c/edid"; then
            d="$(readlink -f "$c/ddc")"
            echo "${d##*/i2c-}"
            return 0
        fi
    done

    return 1
}



####                            Bluetooth devices

#### Controller-independent Bluetooth helpers: they find the dongle a device is connected through,
#### so they keep working whichever dongle bluetoothctl happens to treat as default.

btDevicePath(){
    #### Prints the BlueZ object path of MAC on the dongle it is connected through; returns 1 if not connected
    local mac="${1^^}"
    local h path

    for h in /sys/class/bluetooth/hci[0-9]; do
        
        path="/org/bluez/${h##*/}/dev_${mac//:/_}"
        
        if [ "$(busctl get-property org.bluez "$path" org.bluez.Device1 Connected 2>/dev/null)" == "b true" ]; then
            echo "$path"
            return 0
        fi
    done

    return 1
}


btPairedPath(){
    #### Path of MAC on the dongle it is paired with, connected or not
    local mac="${1^^}"
    local h path
    
    for h in /sys/class/bluetooth/hci[0-9]; do
        
        path="/org/bluez/${h##*/}/dev_${mac//:/_}"
        
        if [ "$(busctl get-property org.bluez "$path" org.bluez.Device1 Paired 2>/dev/null)" == "b true" ]; then
            
            echo "$path"
            
            return 0
        fi
    
    done
    
    return 1
}


bluetoothDongleInfo(){
    local h n u f

    echo -e "\nIdentity, USB link and controller counters, one block per dongle"

    for h in /sys/class/bluetooth/hci[0-9]; do
        
        n=${h##*/}
        
        u=$(dirname "$(readlink -f "$h/device")")
        
        echo -e "\n=== $n"
        
        for f in idVendor idProduct manufacturer product speed version bMaxPower; do
            printf '%-13s %s\n' "$f" "$(cat "$u/$f" 2>/dev/null)"
        done
        hciconfig -a "$n" | grep -E "BD Address|HCI Version|LMP Version|Manufacturer|ACL MTU|RX bytes|TX bytes|errors|Features"
    done


    echo -e "\nFirmware and driver messages since boot"
    journalctl -k -b | grep -E "hci[0-9]: (RTL|CSR)|btusb|rtl_bt"

    echo -e "\nRadio and USB errors since boot"
    journalctl -k -b | grep -ciE "Unexpected (start|continuation) frame"
    journalctl -k -b | grep -iE "usb [0-9.-]+: .*(reset|disconnect|error|over-current)|hci[0-9].*(timeout|failed|error)"


    echo -e "\nLive link numbers, with a device connected through the dongle"
    hcitool -i hci0 tpl B8:7B:C5:51:8B:08 1     # max transmit power (dBm)
    hcitool -i hci0 rssi B8:7B:C5:51:8B:08
    hcitool -i hci0 afh B8:7B:C5:51:8B:08       # channel map in use

}

#### TP-Link UB500 (Newer 5.1 bluetooth)
bluetoothDongleMain="B0:19:21:16:90:1F"

#### Cambridge Silicon Radio (Older 4.0 bluetooth)
bluetoothDongleSecond="00:1A:7D:DA:71:15"

#### A2DP Audio Sink profile ( avoid `LE` link which has no audio )
bluetoothAudioSink="0000110b-0000-1000-8000-00805f9b34fb"    


#### Sony WH-CH720N
bluetoothHeadset="00:A4:1C:04:E1:1F"

#### Other bluetooth controllers
bluetoothController=""

#### Only ps5 controller
ps5Controller="24:A6:FA:8B:8A:B9"

################################################################################################






# userCheck(){
#     local host="$HOSTNAME"
#     hostMain="fred"


#     host=$(stringNormalizeLow "$host")

#     case "$host" in
#         fred) pc="$hostMain" ; pid_log_file="$LXlogs/pids_main.log" ;;
#         federico-hp) pc="$host"; pid_log_file="$LXlogs/pids_extra.log" ;;

#         *) pc="unknown"; pid_log_file="$LXlogs/pids_unknown.log" ;;
#     esac 
# }

userCheck(){
    local user
    user=$(stringNormalizeLow "$USER")
    hostMain="fred"

    case "$user" in
        "$hostMain")   pc="$hostMain";   pid_log_file="$LXlogs/pids_main.log" ;;
        LAPTOP_USER)   pc="federico-hp"; pid_log_file="$LXlogs/pids_extra.log" ;;

        *) pc="unknown"; pid_log_file="$LXlogs/pids_unknown.log" ;;
    esac
}








get_osname(){
    source /etc/os-release
    local sourcedName="${PRETTY_NAME,,}"

    #### Fedora: PRETTY_NAME ends with the edition in parentheses, e.g. "Fedora Linux 45 (KDE Plasma Desktop Edition)".
    #### Dropped here, so osname stays short ("fedora_45") and has no shell special characters
    sourcedName="${sourcedName%% (*}"

    local o=$( stringNormalizeLow "$sourcedName" | sed 's/linux//' )
    osname=$( stringNormalizeNoBlanks "$o" )
}


get_formatted_date(){ date "+%a %b %d %Y %H:%M:%S" ; } #### python %a %b %d %Y %H:%M:%S


get_date_comparison(){ date "+%a %b %d" ; }


get_file_date(){ date "+%Y_%m_%d-%H_%M_%S" ; }    #### python %Y-%m-%d_%H-%M-%S


get_logger_date(){ date "+%Y-%m-%d %H:%M:%S" ; } #### date "+%F %T"


get_de(){

    _systemVar(){
        local raw_de="${XDG_CURRENT_DESKTOP:-${XDG_SESSION_DESKTOP:-$DESKTOP_SESSION}}"
        
        raw_de="${raw_de,,}" #### lowercase                      


        case "$raw_de" in
            *kde*|*plasma*)  echo "kde" ;;
            *gnome*)         echo "gnome" ;;
            *mate*)          echo "mate" ;;
            *xfce*)          echo "xfce" ;;
            *cinnamon*)      echo "cinnamon" ;;
            *)               echo ""; return 1 ;;
        esac
    }

    local DE=$( _systemVar )


    if [ -z "$DE" ]; then
    
    sysLogger w "DE reported is empty, trying with loginctl"

    DE=$( loginctl show-session "$(loginctl | awk '/'"$USER"'/ {print $1; exit}')" -p Desktop --value )
    
        if [ -z "$DE" ]; then
            sysLogger e "Failed to get DE"
            return 1
        else
            sysLogger i "DE reported from loginctl is "$DE""
        fi

    else
        echo "$DE"
    fi
}


check_day_type(){
    dayToCheck=$(date +"%A") #### "%a" --- 3 letter day
    if [ "$dayToCheck" != "Saturday" ] && [ "$dayToCheck" != "Sunday" ]; then typeDay="weekday" ; else typeDay="weekend" ; fi 
}

dateFolder(){ mkdir $(date "+%Y_%m_%d"); }

##################################################

getSysInfoStart(){
userCheck
get_osname
echo -e "________________________________________________________ 
\t
Start time :  "$(get_formatted_date)"
    Running for:  $(whoami)@$osname [$pc]"
}


getSysInfoEnd(){
    echo -e "\t
End time   :  $(get_formatted_date)
    \t"
}


##################################################

createVenv(){
    local venvPath="$HOME/.venv"
    local lock="$HOME/Nextcloud/Python/requirements.lock"

    if [ -d "$venvPath" ]; then sysLogger i "venv already present, not creating"; return 0; fi

    sysLogger i "Creating venv $venvPath \n"

    python3 -m venv "$venvPath" || { sysLogger e "venv creation failed (is python3-venv installed?)"; return 1; }

    source "$venvPath/bin/activate" || { sysLogger e "Cannot activate the venv just created"; return 1; }

    #### Hash-checked: pip refuses any package or dependency whose version or sha256 isn't in the lock
    if [ -s "$lock" ]; then
        pip install --require-hashes -r "$lock" || { sysLogger e "requirements.lock install failed"; deactivate 2>/dev/null || true; return 1; }
    else
        sysLogger e "No requirements.lock found ($lock): generate it with pyLockUpdate"; deactivate 2>/dev/null || true; return 1
    fi

    echo -e "\n\n\n $(python --version) \n $(pip list) \n\n\n"

    deactivate 2>/dev/null || true
    return 0
}


pyLockUpdate(){
    #### Manual upgrade: regenerates requirements.lock (newest versions + sha256 of every package and dependency)
    #### and shows what changed. The next boot (pyVenvUpdate) installs it
    local pyDir="$HOME/Nextcloud/Python"
    local venvPath="$HOME/.venv"

    if [ ! -x "$venvPath/bin/pip-compile" ]; then sysLogger e "pip-compile not found in $venvPath (pip-tools in requirements.txt?)"; return 1; fi

    cp "$pyDir/requirements.lock" "$pyDir/requirements.lock.bak" 2>/dev/null

    ( cd "$pyDir" && "$venvPath/bin/pip-compile" --quiet --upgrade --generate-hashes --allow-unsafe --strip-extras -o requirements.lock requirements.txt ) \
        || { sysLogger e "Lock regeneration failed, previous lock in requirements.lock.bak"; return 1; }

    sysLogger i "requirements.lock regenerated. Version changes:\n$(diff <(grep -E '^[^ #].*==' "$pyDir/requirements.lock.bak" 2>/dev/null) <(grep -E '^[^ #].*==' "$pyDir/requirements.lock"))"
}


py(){
    local venvPath="$HOME/.venv"
    local pyScript="${1:-}"
    local pyArgs=( "${@:2}" )          #### everything after the script path; $@ is never mutated
    local filename extension rc

    filename=$(basename -- "$pyScript")
    extension="${filename##*.}"

    venvRecheck(){
        sysLogger e "Venv corrupted, cannot activate. Deleting it and recreating..."

        #### Unset current active venv state cleanly before wiping
        deactivate 2>/dev/null || true

        [ -n "$venvPath" ] || { sysLogger e "venvPath empty, refusing rm -rf"; return 1; }
        rm -rf "$venvPath"

        createVenv                       || { sysLogger e "Venv recreation failed";   return 1; }
        "$venvPath/bin/python" --version || { sysLogger e "Venv missing or corrupted"; return 1; }
        source "$venvPath/bin/activate"  || { sysLogger e "Failed to activate venv";   return 1; }
    }

    if [ "$extension" != 'py' ] || [ ! -f "$pyScript" ] ; then sysLogger e "Not a python script"; return 1; fi

    if [ ! -d "$venvPath" ]; then
        sysLogger w "Venv not found in expected path: $venvPath , creating..."
        createVenv || return 1
    fi

    #### Suppress 'No such file' stderr
    source "$venvPath/bin/activate" 2>/dev/null || venvRecheck || return 1

    python "$pyScript" "${pyArgs[@]}"
    rc=$?

    deactivate 2>/dev/null || true
    return "$rc"
}

##################################################


raiseAlarm(){
    local sysInfoCache="${XDG_RUNTIME_DIR}/sysInfo.cache"
    local configFile="$HOME/Nextcloud/Linux/docu/Ntfy/cfg_ntfy_topic.txt" #### key generated using `echo "alarm-$(openssl rand -hex 12)" > "$HOME/Nextcloud/Linux/docu/Ntfy/cfg_ntfy_topic.txt"`
    
    local body="${1:-No other info provided}"
    local prio="Priority: urgent"
    local ntfyForward=false

    local host os title


    if [ -s "$configFile" ]; then ntfyForward=true; fi


    if [ -s "$sysInfoCache" ]; then
        source "$sysInfoCache" || { echo "ERROR - sourcing file "$sysInfoCache" failed.";  }
    else
        if [ -f "$HOME/.bash_common" ]; then 
            source "$HOME/.bash_common"; 
        
        else 
            echo "[CRITICAL ERROR] Bash module not found: "$HOME/.bash_common"" 
        fi
    fi

    host="${hostPc:-}"
    os="${osName:-}"
    
    if [ -z "$host" ] || [ -z "$os" ]; then
        userCheck || { echo "[ERROR]: userCheck failed to execute"; host='ND'; }
        get_osname || { echo "[ERROR]: get_osname failed to execute"; os='ND' ; }

        host="${pc:-ND}"; os="${osname:-ND}"
    fi


    # title="Title: 🚨 Error from $host@$os"
    title="🚨 Error from $host@$os"


    notify-send -u critical -i dialog-error -a "$title" "🚨 $body" > /dev/null 2>&1 &


    #### Forward to Ntfy app only if the config is present
    #### The app expectes a literal `Title: ` to show the correct title in the notification
    if $ntfyForward; then
        curl -s -m 10 -H "Title: $title" -H "$prio" -d "$body" "https://ntfy.sh/$(< "$configFile")" > /dev/null 2>&1 &
    fi
}


sysLogger(){
    local logType="${1:-}"
    local logBody="${2:-}"
    local caller="${FUNCNAME[1]:-MAIN}"
    local DEBUG="${DEBUG:-false}"
    local color=""
    local reset=""

    #### Called through a wrapper (PID_sysLogger, *debugLogger): skip it and report the real caller
    if [[ ${FUNCNAME[1]} == PID_sysLogger || ${FUNCNAME[1]} == *debugLogger ]]; then caller="${FUNCNAME[2]:-MAIN}"; fi

    #### Syslogger gets used a lot, avoid the double fork (cannot be POSIX as is anyways)
    #### logType=$( echo "$logType" | tr '[:lower:]' '[:upper:]' )
    logType="${logType^^}"

    case "$logType" in
        W) logType="WARNING"; color='\e[33m' ;;
        I) logType="INFO";    color='\e[32m' ;;
        E) logType="ERROR";   color='\e[31m' ;;
        
        D|DEBUG) if [ "$DEBUG" == true ]; then
                     logType="DEBUG"; color='\e[36m'
                 else
                     return 0
        fi ;;


        *) echo "[ERROR] Type '$logType' is not a valid log type"; return 1 ;;
    esac

    #### Color only when stdout is a terminal; files, pipes and $(...) stay plain
    if [ -t 1 ]; then reset='\e[0m'; else color=""; fi

    echo -e "[${color}${logType}${reset}] {$caller} $(get_logger_date) -> $logBody"
}


PID_sysLogger(){
    #### sysLogger appended to the PID log; sysLogger reports the real caller and stays uncolored in a file
    if [ -z "${pid_log_file:-}" ]; then
        echo "[ERROR] PID_sysLogger: pid_log_file not set (userCheck not run?) -> ${2:-}" >&2
        return 1
    fi

    sysLogger "$@" >> "$pid_log_file"
}


debugLogger(){
    if [ "$DEBUG" == true ]; then sysLogger DEBUG "$1"; fi
}


PID_debugLogger(){
    if [ "$DEBUG" == true ]; then sysLogger DEBUG "$1"  >> "$pid_log_file"; fi  
}


EX_PID_debugLogger(){
    if [ "$DEBUG" == true ]; then sysLogger DEBUG "$1" >> "${XDG_RUNTIME_DIR}/exclusive_beforePID.log"; fi   
}


kindLogger(){ 
    local logBody="${1:-}"
    if [ -z "$logBody" ]; then return 1; fi
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $logBody" ; 
} 


fileReader(){
    local file="${1:-}"

    #### Optional, seconds: an older file means its collector stopped, value gets a ⏳ prefix
    local maxAge="${2:-}"       
    local value now age

    #### Bash built-in $(<file): reads the file without forking to cat (not POSIX)
    if [ -r "$file" ]; then value=$(<"$file")
    else value="?"; fi

    if [ -n "$maxAge" ] && [ "$value" != "?" ]; then
        printf -v now '%(%s)T' -1                       #### current epoch, builtin, no fork
        age=$(( now - $(stat -c %Y "$file") ))          #### file's last write, in seconds ago
        if [ "$age" -gt "$maxAge" ]; then value="⏳$value"; fi
    fi

    echo "$value"
}


uptimeHMS(){ #### Uptime since boot as hh:mm:ss (hours are NOT capped at 24, e.g. 27:03:10)
    local upSec
    read -r upSec _ < /proc/uptime      #### "97390.42 381122.10" -> first field = seconds since boot
    upSec=${upSec%.*}                   #### drop the decimals, bash only does integer math
    printf '%02d:%02d:%02d\n' $(( upSec / 3600 )) $(( upSec % 3600 / 60 )) $(( upSec % 60 ))
}



atomicWrite(){
    #### Takes the wanted filename, the path and the body and applies the `atomic write` process
    local fileName="${1:-}"
    local destination="${2:-}"
    local body="${3:-}"
    local tempFile destFile

    if [ -z "$fileName" ] || [ -z "$destination" ] || [ -z "$body" ]; then echo -e "Usage: atomicWrite <fileName> <destination> <body>"; return 1; fi

    tempFile=$(mktemp "$destination/tmp_$fileName.XXXXXX") || { sysLogger e "Failed to create temp file in $destination"; return 1; }

    destFile=""$destination"/"$fileName""

    #### `echo` might be unsafe here as it would treat a body like '-n' or '-e' as an option and not print it
    printf '%s\n' "$body" > "$tempFile" || { sysLogger e "Failed to write into "$tempFile"" ; rm -f "$tempFile"; return 1; }

    if [ -r "$tempFile" ]; then
        
        mv "$tempFile" "$destFile" || { sysLogger e "Failed to move "$tempFile" to "$destFile"; removing temp file"; rm -f "$tempFile"; return 1; }
    else
        sysLogger e "Unreadable file "$tempFile""; return 1
    fi
}


sysInfoCache(){ #### Caches system info to avoid multiple executions of the same functions
    local user osName hostPc lxPath pyPath
    local body=() 

    userCheck  || { echo "userCheck failed" ; return 1;  }
    get_osname || { echo "get_osname failed" ; return 1;  }

    hostPc="$pc"
    osName="$osname"
    user=$(whoami)
    lxPath="$LXscripts"
    pyPath="$PYscripts"
    
    #### Names of the variables written to the cache. Each value goes through printf %q (shell-quoted),
    #### so a value with spaces, parentheses or other special characters can never break the `source` of the cache
    local vars=( 
        hostPc 
        hostMain 
        osName 
        user 
        lxPath
        pyPath 
        pid_log_file
        )
    local name line
    
    local functionsToCache=( 
        "fileReader"
        "sysLogger"
        "get_formatted_date"
        "get_date_comparison"
        "get_file_date"
        "get_logger_date"
        "raiseAlarm"
        "atomicWrite"
        )

    for name in "${vars[@]}"; do 
        printf -v line '%s=%q' "$name" "${!name}"       #### ${!name} = value of the variable called $name
        body+=$( echo -e "\n$line\n" )  
    done


    for func in "${functionsToCache[@]}"; do
        body+=$( echo -e "\n\n$(typeset -fp $func)\n\n" )  
    done

    atomicWrite "sysInfo.cache" "${XDG_RUNTIME_DIR}" "$body" || { echo "ERROR - atomicWrite failed" ; return 1 ; }
}


lockManager(){
    local lockName="${1:-}"

    if [ -z "$lockName" ]; then PID_sysLogger e "No lock passed"; return 1; fi
    mkdir "$lockName" || { PID_sysLogger e "Lock already present: $lockName"; return 1; }
}


cp2(){
    #### Replaces the old -- alias cp2="rsync -ah --progress"
    local file="${1:-}"
    local copy="${2:-}"

    if [ -z "$file" ] || [ -z "$copy" ]; then echo "Usage: cp2 <file> <copy>"; return 1; fi

    if [ ! -d "$file" ] && [ ! -f "$file" ] ; then echo ""$file" does not exist"; return 1; fi

    #### -hh = human-readable level 3: sizes in units of 1024 (K, M, G), like ls -h / df -h
    rsync -ahh --progress "$file" "$copy"
}


zip2(){
    #### Replaces the old -- alias zip2="7z a -mmt=8"
    local targetArchive="${1:-}"

    if [ -z "$targetArchive" ] || [ "$#" -lt 2 ]; then echo "Usage: zip2 <archive.zip> <file|folder> [more files/folders...]"; return 1; fi
    shift   #### Drop the archive name: "$@" now holds only the files/folders to add


    #### If the archive provided does not end in a format 7z can create, defaults to .zip
    if [[ ! "${targetArchive,,}" =~ \.(zip|7z|tar|gz|xz|bz2|wim)$ ]]; then targetArchive="${targetArchive%"."}"; targetArchive="${targetArchive}.zip"; fi

    #### One thread per available core on whichever machine this runs
    7z a -mmt="$(nproc)" "$targetArchive" "$@"
}


commandCheck(){
    local cmd="${1:-}"
    
    if [ -z "$cmd" ]; then echo "Usage: commandCheck <command to check>"; return 1 ; fi
    
    if ! command -v "$cmd" > /dev/null ; then 
        sysLogger e ""$cmd" command not found"; return 1
    else
        sysLogger DEBUG ""$cmd" command found"
    fi
}


##################################################


stringStrip(){
    local string="${1:-}"

    if [ -n "$string" ]; then
        string="${string#"${string%%[![:space:]]*}"}"  #### remove leading
        string="${string%"${string##*[![:space:]]}"}"  #### remove trailing
        echo "$string"

    else echo -e "Usage VAR=\$( stringStrip \$STRING )" >&2; return 1; fi
}


stringFullStrip(){ #### Removes multiple spaces in between too 
    local string="${1:-}"

    if [ -n "$string" ]; then
        string=$( echo "$string" | awk '{$1=$1;print}' ) #### / awk '{$1=$1};1'
        echo "$string"

    else echo -e "Usage VAR=\$( stringFullStrip \$STRING )" >&2; return 1; fi
}


stringUpper(){
    local string="${1:-}"

    if [ -n "$string" ]; then echo "$string" | tr '[:lower:]' '[:upper:]' #### NON-POSIX -- echo ${string^^}
    else echo -e "Usage VAR=\$( stringUpper \$STRING )" >&2; return 1; fi
}


stringLower(){
    local string="${1:-}"

    if [ -n "$string" ]; then echo "$string" | tr '[:upper:]' '[:lower:]' #### NON-POSIX -- echo ${string,,}
    else echo -e "Usage VAR=\$( stringLower \$STRING )" >&2; return 1; fi
}


stringNormalizeLow(){
    local string="${1:-}"

    if [ -n "$string" ]; then
        string=$( stringStrip "$string" )
        string=$( stringLower "$string" )
        echo "$string"

    else echo -e "Usage VAR=\$( stringNormalizeLow \$STRING )" >&2; return 1; fi
}


stringNormalizeUpp(){
    local string="${1:-}"

    if [ -n "$string" ]; then
        string=$( stringStrip "$string" )
        string=$( stringUpper "$string" )
        echo "$string"

    else echo -e "Usage VAR=\$( stringNormalizeUpp \$STRING )" >&2; return 1; fi
}


stringNoBlanks(){
    local string="${1:-}"

    if [ -n "$string" ]; then
        string=$( stringFullStrip "$string" )
        string=$( echo "$string" | tr ' ' '_' )
        echo "$string"

    else echo -e "Usage VAR=\$( stringNoBlanks \$STRING )" >&2; return 1; fi
}


stringNormalizeNoBlanks(){
    local string="${1:-}"

    if [ -n "$string" ]; then
        string=$( stringFullStrip "$string" )
        string=$( stringLower "$string" )
        string=$( echo "$string" | tr ' ' '_' )
        echo "$string"

    else echo -e "Usage VAR=\$( stringNormalizeNoBlanks \$STRING )" >&2; return 1; fi
}


fileNewLineStrip(){ 
    #### Collapses multile newlines into 2
    local file="${1:-}"
    if [[ -n "$file" ]]; then
        sed -zi 's/\n[[:blank:]]*\n\([[:blank:]]*\n\)*/\n\n/g' "$file"    
    else sysLogger e "Usage: fileNewLineStrip <file>" 
    fi
}


fileNewLineStripComlete(){ 
    #### Collapses multile newlines
    local file="${1:-}"
    if [[ -n "$file" ]]; then
        sed -zi 's/\n[[:blank:]]*\n\([[:blank:]]*\n\)*/\n/g' "$file"    
    else sysLogger e "Usage: fileNewLineStripComlete <file>" 
    fi
}



################################################################################################


isLinePresent(){
    #### Checks whether a line is present in a file. Whitespace is ignored.
    #### Returns 0 = found, 1 = not found, 2 = usage/file error
    local position="${1:-}"
    local content="${2:-}"
    local file="${3:-}"
    local needle

    if [ -z "$position" ] || [ -z "$content" ] || [ -z "$file" ]; then
        echo "Usage: isLinePresent <whole|start|end|any> <content> <file>"; return 2
    fi
    if [ ! -r "$file" ]; then
        echo "isLinePresent: cannot read "$file""; return 2
    fi

    #### Remove all whitespace from the search text
    needle="$(printf '%s' "$content" | tr -d '[:space:]')"

    #### Remove all whitespace from the file's lines, then compare as plain text
    case "$position" in
        whole) sed 's/[[:space:]]//g' "$file" | grep -qxF -- "$needle" ;;
        any)   sed 's/[[:space:]]//g' "$file" | grep -qF  -- "$needle" ;;
        start) sed 's/[[:space:]]//g' "$file" | awk -v n="$needle" 'index($0, n) == 1 { f=1 } END { exit !f }' ;;
        end)   sed 's/[[:space:]]//g' "$file" | awk -v n="$needle" 'length($0) >= length(n) && substr($0, length($0) - length(n) + 1) == n { f=1 } END { exit !f }' ;;
        *) echo "Invalid position: "$position" (use whole/start/end/any)"; return 2 ;;
    esac
}


_termEmu(){
    local dir="${1:-}"

    commandCheck konsole || return 1

    if [ -d "$dir" ]; then
        konsole --workdir "$dir" &        
    else
        konsole &
    fi

}


_textEd(){
    local args=("$@")

    commandCheck kwrite || return 1
    kwrite "${args[@]}" &
}



################################################################################################
