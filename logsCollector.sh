#!/bin/bash

# ------- COLORS -------
MAGENTA="\033[35;1m"
ORANGE="\033[38;5;214m"
ENDC="\033[0m"

# ------- 1. OS DETECTION -------

OS_DET=$(source /etc/os-release; echo "${ID_LIKE:-$ID}" | awk '{print tolower($1)}')

echo "[*] Detected OS family: $OS_DET"

# 2. ------- LOG + PATTERN DEFINITIONS -------

declare -A UBUNTU_LOGS=(
    [syslog]="/var/log/syslog"
    [auth]="/var/log/auth.log"
    [kern]="/var/log/kern.log"
    [apt_hist]="/var/log/apt/history.log"
    [apt_term]="/var/log/apt/term.log"
    [dpkg]="/var/log/dpkg.log"
    [ufw]="/var/log/ufw.log"
    [fail2ban]="/var/log/fail2ban.log"
    [cloud_init]="/var/log/cloud-init.log"
)
declare -A UBUNTU_PATTERNS=(
    [syslog]="error|fail|critical|oom|panic"
    [auth]="Failed|Invalid|Accepted|authentication"
    [kern]="panic|segfault|I/O|irq|EXT4|fsck"
    [apt_hist]="install|remove|upgrade|broken"
    [apt_term]="failed|dependency|dpkg"
    [dpkg]="error|fail|unpack|configure"
    [ufw]="BLOCK|DENY|reject"
    [fail2ban]="ban|unban|found"
    [cloud_init]="failed|timeout|fatal"
)

declare -A CENTOS_LOGS=(
    [messages]="/var/log/messages"
    [secure]="/var/log/secure"
    [cron]="/var/log/cron"
    [maillog]="/var/log/maillog"
    [dmesg]="/var/log/dmesg"
    [audit]="/var/log/audit/audit.log"
    [selinux]="/var/log/setroubleshoot/setroubleshoot.log"
)
declare -A CENTOS_PATTERNS=(
    [messages]="fail|error|oom|panic|segfault"
    [secure]="Failed|Accepted|authentication|Invalid|sudo"
    [cron]="FAILED|BAD|ORPHAN"
    [maillog]="reject|defer|error"
    [dmesg]="I/O|error|panic|irq|segfault"
    [audit]="denied|AVC|failure"
    [selinux]="AVC|denied|violation"
)

declare -A SUSE_LOGS=(
    [messages]="/var/log/messages"
    [warn]="/var/log/warn"
    [audit]="/var/log/audit/audit.log"
    [firewall]="/var/log/firewall"
)
declare -A SUSE_PATTERNS=(
    [messages]="fail|critical|oom|kernel|panic"
    [warn]="warn|deprecated|error"
    [audit]="denied|AVC|failure"
    [firewall]="DROP|REJECT|DENY"
)

declare -A ARCH_LOGS=(
    [journal]="/var/log/journal"
    [pacman]="/var/log/pacman.log"
    [kernel]="/var/log/kern.log"
    [auth]="/var/log/auth.log"
)
declare -A ARCH_PATTERNS=(
    [journal]="error|warn|critical|panic"
    [pacman]="install|upgrade|remove|failed"
    [kernel]="panic|irq|I/O|segfault"
    [auth]="Failed|Invalid|Accepted"
)

declare -A FREEBSD_LOGS=(
    [messages]="/var/log/messages"
    [auth]="/var/log/auth.log"
    [security]="/var/log/security"
    [maillog]="/var/log/maillog"
    [cron]="/var/log/cron"
    [debug]="/var/log/debug.log"
)
declare -A FREEBSD_PATTERNS=(
    [messages]="fail|panic|error|critical"
    [auth]="Failed|Invalid|Accepted"
    [security]="attack|login|denied|violation"
    [maillog]="reject|defer|error"
    [cron]="FAILED|BAD|error"
    [debug]="error|warn|critical"
)

declare -A PROXMOX_LOGS=(
    [pve_tasks]="/var/log/pve/tasks"
    [pvedaemon]="/var/log/pvedaemon"
    [pveproxy]="/var/log/pveproxy"
    [pvestatd]="/var/log/pvestatd.log"
    [qemu]="/var/log/qemu-server"
    [lxc]="/var/log/lxc"
)
declare -A PROXMOX_PATTERNS=(
    [pve_tasks]="error|failed|timeout"
    [pvedaemon]="error|panic|unable"
    [pveproxy]="error|auth|forbidden"
    [pvestatd]="timeout|fail|vm"
    [qemu]="error|fail|blocked|migration|qmp"
    [lxc]="error|fail|stopped|timeout"
)

# ------- 3. MERGING MAPS BASED ON OS -------

declare -A FOLDERS
declare -A PATTERNS

case "$OS_DET" in
    ubuntu|debian)
        for k in "${!UBUNTU_LOGS[@]}";       do FOLDERS[$k]="${UBUNTU_LOGS[$k]}"; done
        for k in "${!UBUNTU_PATTERNS[@]}";   do PATTERNS[$k]="${UBUNTU_PATTERNS[$k]}"; done
        ;;
    centos|rhel)
        for k in "${!CENTOS_LOGS[@]}";       do FOLDERS[$k]="${CENTOS_LOGS[$k]}"; done
        for k in "${!CENTOS_PATTERNS[@]}";   do PATTERNS[$k]="${CENTOS_PATTERNS[$k]}"; done
        ;;
    suse)
        for k in "${!SUSE_LOGS[@]}";         do FOLDERS[$k]="${SUSE_LOGS[$k]}"; done
        for k in "${!SUSE_PATTERNS[@]}";     do PATTERNS[$k]="${SUSE_PATTERNS[$k]}"; done
        ;;
    arch)
        for k in "${!ARCH_LOGS[@]}";         do FOLDERS[$k]="${ARCH_LOGS[$k]}"; done
        for k in "${!ARCH_PATTERNS[@]}";     do PATTERNS[$k]="${ARCH_PATTERNS[$k]}"; done
        ;;
    freebsd)
        for k in "${!FREEBSD_LOGS[@]}";      do FOLDERS[$k]="${FREEBSD_LOGS[$k]}"; done
        for k in "${!FREEBSD_PATTERNS[@]}";  do PATTERNS[$k]="${FREEBSD_PATTERNS[$k]}"; done
        ;;
    proxmox)
        for k in "${!PROXMOX_LOGS[@]}";      do FOLDERS[$k]="${PROXMOX_LOGS[$k]}"; done
        for k in "${!PROXMOX_PATTERNS[@]}";  do PATTERNS[$k]="${PROXMOX_PATTERNS[$k]}"; done
        ;;
esac

KEYS=("${!FOLDERS[@]}")
keylist=$(IFS=,; echo "${KEYS[*]}")

OUT_DIR="/tmp/logscan"
mkdir -p "$OUT_DIR"
OUTPUT="$OUT_DIR/master.log"
> "$OUTPUT" # purging previouse master.log


# ------- 4. SCANNING LOGS + JSON -------

JSON_OUTPUT="$OUT_DIR/master.json"
> "$JSON_OUTPUT"

echo "{" >> "$JSON_OUTPUT"
first_json=1

for name in "${!FOLDERS[@]}"; do
    src="${FOLDERS[$name]}"
    regex="${PATTERNS[$name]}"
    [[ -f "$src" ]] || { 
        printf "${ORANGE}[i] Missing: $src${ENDC}\n"
        continue
    }

    printf "${MAGENTA}[*] Scanning $src${ENDC}\n"

    # master.log
    awk -v r="$regex" '
    $0 ~ r {
        cmd="date -Iseconds"; cmd | getline ts; close(cmd)
        print ts " | " FILENAME " | " $0
    }' "$src" >> "$OUTPUT"

    # JSON
    matches=$(awk -v r="$regex" '$0 ~ r { gsub(/"/,"\\\""); print $0 }' "$src")
    [[ -z "$matches" ]] && continue

    [[ $first_json -eq 0 ]] && echo "," >> "$JSON_OUTPUT"
    first_json=0

    echo "  \"$name\": {" >> "$JSON_OUTPUT"
    echo "    \"Name\": \"$name\"," >> "$JSON_OUTPUT"
    echo "    \"Description\": [" >> "$JSON_OUTPUT"

    first_desc=1
    while IFS= read -r line; do
        [[ $first_desc -eq 0 ]] && echo "," >> "$JSON_OUTPUT"
        first_desc=0
        echo "      \"$line\"" >> "$JSON_OUTPUT"
    done <<< "$matches"

    echo "    ]" >> "$JSON_OUTPUT"
    echo "  }" >> "$JSON_OUTPUT"
done

echo "" >> "$JSON_OUTPUT"
echo "}" >> "$JSON_OUTPUT"

echo "[+] JSON master log saved: $JSON_OUTPUT"
echo "[+] Plain text master log saved: $OUTPUT"


# ------- 5. SUMMARY -------

# mapping PATH -> KEY
map=""
for k in "${!FOLDERS[@]}"; do
    map+="${FOLDERS[$k]}=$k;"
done

awk -F " \\| " -v map="$map" '
BEGIN {
    # map format: "/var/log/syslog=syslog;/var/log/auth.log=auth;"
    n = split(map, pairs, ";")
    for (i=1; i<=n; i++) {
        split(pairs[i], kv, "=")
        if (kv[1] != "" && kv[2] != "")
            path2name[kv[1]] = kv[2]
    }
}
{
    file = $2   # bo FS = " | "
    if (file in path2name)
        count[path2name[file]]++
}
END {
    print "\n====== SUMMARY ======"
    if (length(count) == 0) {
        print "No matches found."
        exit
    }
    for (k in count)
        print k ": " count[k]
}
' "$OUT_DIR/master.log"
