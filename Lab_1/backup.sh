#!/bin/bash

set -u
umask 077
export PATH=/usr/bin:/bin
export LC_ALL=C

die() {
    printf 'backup: %s\n' "$*" >&2
    exit 1
}

# Translate an IPv4 address to an unsigned 32-bit value.
ipv4_to_int() {
    local address=$1 octet value=0
    [[ $address =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
    for octet in "${BASH_REMATCH[@]:1}"; do
        [[ $octet == 0 || $octet != 0* ]] || return 1
        (( 10#$octet <= 255 )) || return 1
        value=$(( (value << 8) | 10#$octet ))
    done
    printf '%u\n' "$value"
}

# An FTP server sends 220 when it is ready for login.
ftp_is_ready() {
    timeout 3 bash -c '
        exec 3<>"/dev/tcp/$1/$2" || exit 1
        IFS= read -r -n 512 greeting <&3 || exit 1
        [[ $greeting == "220 "* || $greeting == "220-"* ]]
    ' bash "$1" "$2" 2>/dev/null
}

if (( $# < 2 || $# > 3 )); then
    die "Usage: $0 /absolute/dir IPv4/prefix | $0 /absolute/dir IPv4 prefix_or_netmask"
fi

[[ $1 == /* && -d $1 ]] || die 'Source must be an absolute path to an existing directory'
source_dir=$(realpath -e -- "$1") || die 'Cannot resolve source directory'

if (( $# == 2 )); then
    [[ $2 == */* ]] || die 'Use IPv4/prefix or give the mask as a separate argument'
    address=${2%%/*}
    mask_input=${2#*/}
else
    address=$2
    mask_input=$3
fi

ip=$(ipv4_to_int "$address") || die "Invalid IPv4 address: $address"
full_mask=0xffffffff
if [[ $mask_input =~ ^[0-9]{1,2}$ ]]; then
    prefix=$((10#$mask_input))
    (( prefix <= 32 )) || die "Invalid prefix: $mask_input"
    mask=$(( (full_mask << (32 - prefix)) & full_mask ))
else
    mask=$(ipv4_to_int "$mask_input") || die "Invalid netmask: $mask_input"
fi

host_mask=$((full_mask ^ mask))
(( (host_mask & (host_mask + 1)) == 0 )) || die "Non-contiguous netmask: $mask_input"
network=$((ip & mask))
first=$network
last=$((network | host_mask))
# A /31 has two usable endpoints, and a /32 names a single host.
if (( host_mask >= 3 )); then
    first=$((first + 1))
    last=$((last - 1))
fi

netrc_dir=${FTP_BACKUP_NETRC_DIR:-${HOME:?HOME must be set}/.config/ftp-backup}
[[ $netrc_dir == /* && -d $netrc_dir && -r $netrc_dir && -x $netrc_dir ]] ||
    die "Cannot open the directory with FTP credentials: $netrc_dir"

port=${FTP_BACKUP_PORT:-21}
[[ $port =~ ^[0-9]{1,5}$ ]] && (( 10#$port >= 1 && 10#$port <= 65535 )) ||
    die "Invalid FTP port: $port"
port=$((10#$port))

tmp_base=$(realpath -e -- "${TMPDIR:-/tmp}") || die 'Cannot resolve the temporary directory'
tmp_dir=$(mktemp -d -- "$tmp_base/ftp-backup.XXXXXXXXXX") || die 'Cannot create temporary directory'
trap 'rm -rf -- "$tmp_dir"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

stamp=$(date -u +%Y%m%dT%H%M%SZ) || die 'Cannot generate archive timestamp'
archive="backup-$stamp-${tmp_dir##*.}.tar.gz"

if [[ $source_dir == / ]]; then
    parent=/
    entry=.
else
    parent=$(dirname -- "$source_dir")
    entry=$(basename -- "$source_dir")
fi

tar_options=()
if [[ $source_dir == / ]]; then
    tar_options+=(--anchored --no-wildcards "--exclude=.$tmp_dir")
elif [[ $tmp_dir == "$source_dir/"* ]]; then
    tar_options+=(--anchored --no-wildcards "--exclude=$entry/${tmp_dir#"$source_dir/"}")
fi

tar -czf "$tmp_dir/$archive" -C "$parent" "${tar_options[@]}" -- "$entry" ||
    die "Cannot archive directory: $source_dir"

for (( candidate = first; candidate <= last; candidate++ )); do
    printf -v host '%u.%u.%u.%u' \
        "$((candidate >> 24))" "$(((candidate >> 16) & 255))" \
        "$(((candidate >> 8) & 255))" "$((candidate & 255))"
    printf 'Checking FTP at %s:%s\n' "$host" "$port"
    ftp_is_ready "$host" "$port" || continue

    credentials="$netrc_dir/$host.netrc"
    if [[ ! -f $credentials || ! -r $credentials ]]; then
        printf 'FTP at %s:%s has no configured credentials\n' "$host" "$port"
        continue
    fi

    if curl --disable --noproxy '*' --proto '=ftp' --globoff --ftp-skip-pasv-ip \
        --silent --show-error --connect-timeout 3 --speed-limit 1 --speed-time 30 \
        --netrc-file "$credentials" \
        --upload-file "$tmp_dir/$archive" \
        --quote "-RNFR $archive.part" --quote "-RNTO $archive" \
        "ftp://$host:$port/$archive.part"; then
        printf 'Backup saved at ftp://%s:%s/%s\n' "$host" "$port" "$archive"
        exit 0
    fi
done

die 'No FTP host in this subnet accepted the archive'
