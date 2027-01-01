#!/bin/sh
# RA80-02 R0203 "V2 platform.sh": the ONLY code that writes the other slot (docs/ra80-02-dual-openwrt-ab.md section 4).
# Sourced by /usr/sbin/ra80-ota. Replaces the generic sysupgrade/nand.sh dispatch for this board: no raw/FIT/UBIFS
# containers, no default-partition fallback, no fallback to the merged B+overlay, no write to the running slot or mtd20.
# Prefix RA80_AB_ROOT (tests only, same seam rule as the guard) is applied to /sys /proc /dev /tmp /etc.

V2_PEB=131072
V2_SLOT_PEBS=240
V2_SIZE=31457280
# slot  label     offset      mtd
V2_SLOT0="rootfs 11010048 18"
V2_SLOT1="rootfs_1 42467328 19"
V2_OVERLAY_OFFSET=73924608

v2_fact() { [ "$(cat "$1" 2>/dev/null)" = "$2" ]; }

# running slot: ubi0 mtd + label + offset + size + exactly one ubi.mtd= on the command line (same proof as the guard)
v2_running_slot() {
	local n lbl off cmd v
	n=$(cat "$R/sys/class/ubi/ubi0/mtd_num" 2>/dev/null) || return 1
	case "$n" in
	18) set -- $V2_SLOT0 ;;
	19) set -- $V2_SLOT1 ;;
	*) return 1 ;;
	esac
	lbl=$1; off=$2
	v2_fact "$R/sys/class/mtd/mtd$n/name" "$lbl" && v2_fact "$R/sys/class/mtd/mtd$n/offset" "$off" &&
		v2_fact "$R/sys/class/mtd/mtd$n/size" "$V2_SIZE" || return 1
	cmd=$(cat "$R/proc/cmdline") || return 1
	v=$(printf '%s\n' "$cmd" | awk '{for(i=1;i<=NF;i++) if ($i ~ /^ubi\.mtd=/) {n++; a=$i}} END {if (n==1) print substr(a,9); else exit 1}') || return 1
	[ "$v" = "$lbl" ] || return 1
	[ "$n" = 18 ] && echo 0 || echo 1
}

# target mtd number of the slot that is NOT running. Refuses on any ambiguity: the label must exist exactly once,
# at the pinned offset and size, at the pinned number, mtd20 must still be the overlay at its offset, and the
# target must not be the running slot.
v2_target_mtd() { # <running slot>
	local run=$1 tgt tl to tn d cnt=0 n
	case "$run" in 0) set -- $V2_SLOT1 ;; 1) set -- $V2_SLOT0 ;; *) return 1 ;; esac
	tl=$1; to=$2; tn=$3
	[ "$run" = 0 ] && tgt=1 || tgt=0
	for d in "$R"/sys/class/mtd/mtd[0-9]*; do
		[ -e "$d/name" ] || continue
		[ "$(cat "$d/name")" = "$tl" ] && cnt=$((cnt + 1))
	done
	[ "$cnt" = 1 ] || { echo "label $tl present $cnt times (need exactly 1)" >&2; return 1; }
	v2_fact "$R/sys/class/mtd/mtd$tn/name" "$tl" && v2_fact "$R/sys/class/mtd/mtd$tn/offset" "$to" &&
		v2_fact "$R/sys/class/mtd/mtd$tn/size" "$V2_SIZE" || { echo "mtd$tn is not $tl at $to/$V2_SIZE" >&2; return 1; }
	v2_fact "$R/sys/class/mtd/mtd20/name" overlay && v2_fact "$R/sys/class/mtd/mtd20/offset" "$V2_OVERLAY_OFFSET" ||
		{ echo "mtd20 is not the overlay at its pinned offset" >&2; return 1; }
	n=$(cat "$R/sys/class/ubi/ubi0/mtd_num" 2>/dev/null)
	[ "$n" != "$tn" ] || { echo "target mtd$tn is the running slot" >&2; return 1; }
	[ ! -e "$R/sys/class/ubi/ubi1" ] || { echo "ubi1 is already attached" >&2; return 1; }
	[ -c "$R/dev/mtd$tn" ] || [ -n "$R" ] && [ -e "$R/dev/mtd$tn" ] || { echo "no node /dev/mtd$tn" >&2; return 1; }
	echo "$tn"
}

# the staged image must be whole PEBs, at most the slot, and every PEB must start with the UBI EC magic
v2_image_sane() { # <file>
	local f=$1 sz n i
	sz=$(wc -c < "$f") || return 1
	[ "$sz" -gt 0 ] && [ $((sz % V2_PEB)) -eq 0 ] || { echo "image size $sz is not a whole number of PEBs" >&2; return 1; }
	n=$((sz / V2_PEB))
	[ "$n" -le "$V2_SLOT_PEBS" ] || { echo "image has $n PEBs, slot has $V2_SLOT_PEBS" >&2; return 1; }
	i=0
	while [ "$i" -lt "$n" ]; do
		[ "$(dd if="$f" bs=$V2_PEB skip="$i" count=1 2>/dev/null | head -c4)" = 'UBI#' ] || { echo "PEB $i has no UBI EC header" >&2; return 1; }
		i=$((i + 1))
	done
}

# write the image into the target slot ONLY, attach it as ubi1 by mtd number, read back both volumes against the
# signed digests, put the keep-config tar into its rootfs_data, detach. $1 mtd number, $2 image, $3 config tar,
# $4 kernel size, $5 kernel sha, $6 rootfs size, $7 rootfs sha. Every failure leaves env untouched (nothing here
# writes the environment); the target is invalid until re-written.
v2_write_target() {
	local tn=$1 img=$2 cfg=$3 ksz=$4 ksha=$5 rsz=$6 rsha=$7 mnt=$R/tmp/ra80-ota/newroot rc=0
	ubiformat "$R/dev/mtd$tn" -f "$img" -y -q || { echo "ubiformat of mtd$tn failed" >&2; return 1; }
	ubiattach -m "$tn" -d 1 -O 2048 >/dev/null 2>&1 || ubiattach -m "$tn" -d 1 >/dev/null || { echo "cannot attach mtd$tn as ubi1" >&2; return 1; }
	{
		v2_fact "$R/sys/class/ubi/ubi1/mtd_num" "$tn" &&
		v2_fact "$R/sys/class/ubi/ubi1_0/name" kernel && v2_fact "$R/sys/class/ubi/ubi1_1/name" rootfs &&
		v2_fact "$R/sys/class/ubi/ubi1_2/name" rootfs_data
	} || { echo "volume table of the written slot is not kernel/rootfs/rootfs_data" >&2; rc=1; }
	if [ "$rc" = 0 ]; then
		[ "$(head -c "$ksz" "$R/dev/ubi1_0" | sha256sum | cut -d' ' -f1)" = "$ksha" ] || { echo "kernel volume read-back differs from the manifest" >&2; rc=1; }
	fi
	if [ "$rc" = 0 ]; then
		[ "$(head -c "$rsz" "$R/dev/ubi1_1" | sha256sum | cut -d' ' -f1)" = "$rsha" ] || { echo "rootfs volume read-back differs from the manifest" >&2; rc=1; }
	fi
	if [ "$rc" = 0 ]; then
		mkdir -p "$mnt" && mount -t ubifs ubi1:rootfs_data "$mnt" || { echo "cannot mount the new rootfs_data" >&2; rc=1; }
		if [ "$rc" = 0 ]; then
			cp "$cfg" "$mnt/sysupgrade.tgz" && sync && cmp -s "$cfg" "$mnt/sysupgrade.tgz" || { echo "keep-config tar read-back differs" >&2; rc=1; }
			umount "$mnt" || rc=1
		fi
	fi
	ubidetach -d 1 >/dev/null 2>&1 || :
	return "$rc"
}
