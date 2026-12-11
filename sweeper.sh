#!/usr/bin/env bash
# MM    MM              dd           bb                         lll  1  hh      333333
# MMM  MMM   aa aa      dd   eee     bb      yy   yy      aa aa lll 111 hh         3333 nn nnn
# MM MM MM  aa aaa  dddddd ee   e    bbbbbb  yy   yy     aa aaa lll  11 hhhhhh    3333  nnn  nn
# MM    MM aa  aaa dd   dd eeeee     bb   bb  yyyyyy    aa  aaa lll  11 hh   hh     333 nn   nn
# MM    MM  aaa aa  dddddd  eeeee    bbbbbb       yy     aaa aa lll 111 hh   hh 333333  nn   nn
#                                             yyyyy
# Support - al1h3n(tg,ds) | Donate me - paypal.me/al1h3n
# Part of the Cleanus Pack.
# ==============================================================================

if [ -t 1 ];then
	GREEN="\e[32m"; YELLOW="\e[33m"; RED="\e[31m"; RESET="\e[0m"
	PINK="\033[38;5;213m"; PURPLE="\033[38;5;171m"; VIOLET="\033[38;5;141m"
	YELLOW2="\033[38;5;226m"; CYAN="\033[38;5;37m"; AZURE="\033[38;5;33m"
	ROSE="\033[38;5;197m"; LIME="\033[38;5;46m"
	echo -e "\033]0;Sweeper v2 - al1h3n | PART of Cleanus Pack\007"
else
	GREEN=""; YELLOW=""; RED=""; RESET=""
	PINK=""; PURPLE=""; VIOLET=""; YELLOW2=""
	CYAN=""; AZURE=""; ROSE=""; LIME=""
fi

if [ "$EUID" -ne 0 ];then
	echo -e "${YELLOW}Elevation needed. Restarting with sudo..${RESET}"
	exec sudo "${BASH:-bash}" "$0" "$@"
fi

TOTAL_DISK_FREED_KB=0

exists(){
	command -v "$1" >/dev/null 2>&1
}

interactive(){
	[ -t 0 ]
}

# POSIX KiB size of a path (works on Linux, FreeBSD, OpenBSD, macOS).
size_kb(){
	[ -e "$1" ] || { echo 0; return 0; }
	du -sk "$1" 2>/dev/null | awk '{print $1+0; exit}'
}

fmt_kb(){
	awk -v kb="${1:-0}" 'BEGIN{
		if (kb <= 0) { print "0 B"; exit }
		if (kb < 1024) { printf "%d KiB\n", kb; exit }
		if (kb < 1048576) { printf "%.1f MiB\n", kb/1024; exit }
		printf "%.2f GiB\n", kb/1048576
	}'
}

# Deletes visible AND hidden contents of a directory, then prints actual freed space.
clean_dir_contents(){
	local dir="$1" before after freed
	[ -d "$dir" ] || { echo 0; return 0; }
	before=$(size_kb "$dir")
	(shopt -s dotglob nullglob; rm -rf -- "${dir:?}/"*) 2>/dev/null
	after=$(size_kb "$dir")
	freed=$(( before > after ? before - after : 0 ))
	TOTAL_DISK_FREED_KB=$(( TOTAL_DISK_FREED_KB + freed ))
	echo "$freed"
}

mem_avail_kb(){
	[ -r /proc/meminfo ] || { echo 0; return 0; }
	awk '/^MemAvailable:/{a=$2} /^MemFree:/{f=$2} END{print (a>0 ? a : f)+0}' /proc/meminfo
}

truncate_log(){
	[ -f "$1" ] || return 0
	local before after freed
	before=$(size_kb "$1")
	truncate -s 0 "$1" 2>/dev/null || return 0
	after=$(size_kb "$1")
	freed=$(( before > after ? before - after : 0 ))
	TOTAL_DISK_FREED_KB=$(( TOTAL_DISK_FREED_KB + freed ))
}

missing(){
	echo -e "${RED} -> $1 not found, skipping.${RESET}"
}

run_as_user(){
	local user="$1"; shift
	if [ -z "$user" ] || [ "$user" = "root" ];then
		"$@"
	elif exists sudo;then
		sudo -H -u "$user" "$@"
	elif exists su;then
		su -s /bin/sh "$user" -c "$(printf '%q ' "$@")"
	else
		return 1
	fi
}

# Identify a non-root user for tools that refuse root (brew, yay, paru).
NON_ROOT_USER="${SUDO_USER:-}"
if [ -z "$NON_ROOT_USER" ] || [ "$NON_ROOT_USER" = "root" ];then
	NON_ROOT_USER=""
	for d in /home/* /Users/*;do
		[ -d "$d" ] || continue
		u=$(basename "$d")
		if [ "$u" != "Shared" ] && id "$u" >/dev/null 2>&1;then
			NON_ROOT_USER="$u"
			break
		fi
	done
fi

echo -e "${PINK}Sweeper by${RESET} ${PURPLE}al1h3n${RESET} | ${VIOLET}PART${RESET} of ${YELLOW2}Cleanus Pack${RESET}"
echo -e "${GREEN}=========================================="
echo -e "    STARTING SYSTEM MAINTENANCE TASK      "
echo -e "==========================================${RESET}"

echo -e "\n${CYAN}[1/2] Cleaning system (trash, caches, logs, tmp, dumps, memory)...${RESET}"

echo " -> Cleaning temporary files (/tmp, /var/tmp, systemd-tmpfiles)..."
if exists systemd-tmpfiles;then systemd-tmpfiles --clean 2>/dev/null;fi

before=$(size_kb /tmp)
find /tmp -mindepth 1 -maxdepth 1 \
	! -name '.X11-unix' \
	! -name '.ICE-unix' \
	! -name '.XIM-unix' \
	! -name '.font-unix' \
	! -name '.Test-unix' \
	! -name 'systemd-private-*' \
	! -name 'tmux-*' \
	! -name 'ssh-*' \
	! -name 'screens' \
	-exec rm -rf -- {} + 2>/dev/null
after=$(size_kb /tmp)
freed=$(( before > after ? before - after : 0 ))
TOTAL_DISK_FREED_KB=$(( TOTAL_DISK_FREED_KB + freed ))
echo -e "${GREEN}    freed $(fmt_kb "$freed") from /tmp${RESET}"

if [ -d /var/tmp ];then
	before=$(size_kb /var/tmp)
	find /var/tmp -mindepth 1 -maxdepth 1 \
		! -name 'systemd-private-*' \
		-exec rm -rf -- {} + 2>/dev/null
	after=$(size_kb /var/tmp)
	freed=$(( before > after ? before - after : 0 ))
	TOTAL_DISK_FREED_KB=$(( TOTAL_DISK_FREED_KB + freed ))
	echo -e "${GREEN}    freed $(fmt_kb "$freed") from /var/tmp${RESET}"
fi

echo " -> Cleaning logs & crash dumps..."
before=$(size_kb /var/log)
find /var/log -type f \( \
	-name '*.gz' -o -name '*.xz' -o -name '*.zst' -o -name '*.bz2' \
	-o -name '*.old' -o -name '*.[0-9]' \
\) -delete 2>/dev/null
if exists journalctl;then journalctl --rotate --vacuum-time=1s 2>/dev/null;fi
after=$(size_kb /var/log)
freed=$(( before > after ? before - after : 0 ))
TOTAL_DISK_FREED_KB=$(( TOTAL_DISK_FREED_KB + freed ))

for lf in /var/log/alternatives.log /var/log/syslog /var/log/messages /var/log/kern.log /var/log/daemon.log;do
	truncate_log "$lf"
done

clean_dir_contents /var/lib/systemd/coredump >/dev/null
clean_dir_contents /var/crash >/dev/null

echo " -> Cleaning user caches, trash & dev caches..."
for user_dir in /root /home/* /Users/*;do
	[ -d "$user_dir" ] || continue
	user_name=$(basename "$user_dir")
	[ "$user_name" = "Shared" ] && continue
	id "$user_name" >/dev/null 2>&1 || continue

	echo -e " -> Cleaning trash & cache for ${ROSE}${user_name}${RESET}"
	c_freed=$(clean_dir_contents "$user_dir/.cache")
	t_freed=$(clean_dir_contents "$user_dir/.local/share/Trash")
	if [ -d "$user_dir/Library/Caches" ];then
		mc_freed=$(clean_dir_contents "$user_dir/Library/Caches")
		c_freed=$(( c_freed + mc_freed ))
	fi
	if [ -d "$user_dir/.Trash" ];then
		mt_freed=$(clean_dir_contents "$user_dir/.Trash")
		t_freed=$(( t_freed + mt_freed ))
	fi
	# Cargo caches (no built-in cargo cache cleaner without cargo-cache)
	clean_dir_contents "$user_dir/.cargo/registry/cache" >/dev/null
	clean_dir_contents "$user_dir/.cargo/registry/src" >/dev/null
	clean_dir_contents "$user_dir/.cargo/git/db" >/dev/null
	echo -e "${GREEN}    freed $(fmt_kb "$c_freed") of cache, $(fmt_kb "$t_freed") of trash${RESET}"
done

echo " -> Rebuilding font cache..."
clean_dir_contents /var/cache/fontconfig >/dev/null
if exists fc-cache;then fc-cache -rfv >/dev/null 2>&1;else missing fc-cache;fi

echo " -> Reclaiming Linux kernel page/slab cache & compacting memory..."
sync
mem_before=$(mem_avail_kb)
if [ -w /proc/sys/vm/drop_caches ];then
	echo 3 >/proc/sys/vm/drop_caches 2>/dev/null || echo -e "${YELLOW} -> Could not drop caches.${RESET}"
else
	echo -e "${YELLOW} -> /proc/sys/vm/drop_caches unavailable on this OS/container.${RESET}"
fi
if [ -w /proc/sys/vm/compact_memory ];then
	echo 1 >/proc/sys/vm/compact_memory 2>/dev/null || true
fi
mem_after=$(mem_avail_kb)
mem_reclaimed=$(( mem_after > mem_before ? mem_after - mem_before : 0 ))
echo -e "${GREEN}    reclaimed $(fmt_kb "$mem_reclaimed") of kernel page/slab cache${RESET}"

if exists swapoff && [ -r /proc/swaps ];then
	if grep -q '^/dev/zram' /proc/swaps 2>/dev/null;then
		echo -e "${YELLOW} -> Active zram swap detected; skipping swapoff -a (swapon -a would not restore zram).${RESET}"
	else
		swap_used_kb=$(awk 'NR>1{u+=$4} END{print u+0}' /proc/swaps)
		avail_now_kb=$(mem_avail_kb)
		if [ "$swap_used_kb" -eq 0 ];then
			echo " -> Swap is already empty."
		elif [ "$avail_now_kb" -gt "$swap_used_kb" ] && swapoff -a && swapon -a;then
			echo -e "${GREEN}    cycled $(fmt_kb "$swap_used_kb") of swap back to RAM${RESET}"
		else
			echo -e "${YELLOW} -> Swap not cycled (not enough free RAM or non-fstab swap).${RESET}"
		fi
	fi
fi

echo -e "\n${AZURE}[2/2] Updating EVERYTHING & purging ALL package manager caches...${RESET}"

# Debian / Ubuntu / Mint / Kali / Proxmox
if exists apt;then
	export DEBIAN_FRONTEND=noninteractive
	apt update
	apt full-upgrade -y
	apt autopurge -y
	apt clean
	rc_pkgs=$(dpkg -l 2>/dev/null | awk '/^rc/{print $2}')
	if [ -n "$rc_pkgs" ];then
		# shellcheck disable=SC2086
		dpkg --purge $rc_pkgs
	fi
elif exists apt-get;then
	export DEBIAN_FRONTEND=noninteractive
	apt-get update
	apt-get dist-upgrade -y
	apt-get autoremove --purge -y
	apt-get clean
fi

# Fedora / RHEL / CentOS / Alma / Rocky
if exists dnf5;then
	dnf5 upgrade --refresh -y
	dnf5 distro-sync -y
	dnf5 autoremove -y
	if exists dnf4;then dnf4 remove --duplicates -y;fi
	dnf5 clean all
elif exists dnf;then
	dnf upgrade --refresh -y
	dnf remove --duplicates -y
	dnf autoremove -y
	dnf clean all
elif exists yum;then
	yum update -y
	yum autoremove -y
	yum clean all
fi

# Fedora Atomic / Silverblue / Kinoite / CoreOS
if exists rpm-ostree;then
	rpm-ostree upgrade
	rpm-ostree cleanup -bprm
fi

# Arch / EndeavourOS / CachyOS / Manjaro (AUR helpers refuse root; prefer single pass)
if exists paru && [ -n "$NON_ROOT_USER" ];then
	before=$(size_kb /var/cache/pacman/pkg)
	run_as_user "$NON_ROOT_USER" paru -Syu --noconfirm
	run_as_user "$NON_ROOT_USER" paru -c --noconfirm
	run_as_user "$NON_ROOT_USER" paru -Scc --noconfirm
	after=$(size_kb /var/cache/pacman/pkg)
	freed=$(( before > after ? before - after : 0 ))
	TOTAL_DISK_FREED_KB=$(( TOTAL_DISK_FREED_KB + freed ))
	echo -e "${GREEN}    pacman cache freed $(fmt_kb "$freed")${RESET}"
elif exists yay && [ -n "$NON_ROOT_USER" ];then
	before=$(size_kb /var/cache/pacman/pkg)
	run_as_user "$NON_ROOT_USER" yay -Syu --noconfirm
	run_as_user "$NON_ROOT_USER" yay -Ycc --noconfirm
	run_as_user "$NON_ROOT_USER" yay -Scc --noconfirm
	after=$(size_kb /var/cache/pacman/pkg)
	freed=$(( before > after ? before - after : 0 ))
	TOTAL_DISK_FREED_KB=$(( TOTAL_DISK_FREED_KB + freed ))
	echo -e "${GREEN}    pacman cache freed $(fmt_kb "$freed")${RESET}"
elif exists pacman;then
	before=$(size_kb /var/cache/pacman/pkg)
	pacman -Syu --noconfirm
	orphans=()
	while IFS= read -r line;do [ -n "$line" ] && orphans+=("$line");done < <(pacman -Qdttq 2>/dev/null || true)
	[ ${#orphans[@]} -gt 0 ] && pacman -Runs "${orphans[@]}" --noconfirm
	deps=()
	while IFS= read -r line;do [ -n "$line" ] && deps+=("$line");done < <(pacman -Qqd 2>/dev/null || true)
	[ ${#deps[@]} -gt 0 ] && pacman -Rsu "${deps[@]}" --noconfirm
	pacman -Scc --noconfirm
	after=$(size_kb /var/cache/pacman/pkg)
	freed=$(( before > after ? before - after : 0 ))
	TOTAL_DISK_FREED_KB=$(( TOTAL_DISK_FREED_KB + freed ))
	echo -e "${GREEN}    pacman cache freed $(fmt_kb "$freed")${RESET}"
fi

# Alpine
if exists apk;then
	apk update
	apk upgrade
	apk cache purge
fi

# OpenBSD
if exists pkg_add;then
	pkg_add -I -Uu
	syspatch
	fw_update
	pkg_delete -I -a
fi

# FreeBSD vs Termux (both use `pkg`)
if exists pkg;then
	if [ "$(uname -s)" = "FreeBSD" ];then
		pkg upgrade -y
		pkg autoremove -y
		pkg clean -ay
	elif [ -n "${TERMUX_VERSION:-}" ];then
		pkg upgrade -y
		apt autopurge -y
		apt clean
	fi
fi

# NetBSD / pkgsrc
if exists pkgin;then
	pkgin -y update
	pkgin -y full-upgrade
	pkgin -y autoremove
	pkgin clean
fi

# openSUSE
if exists zypper;then
	zypper ref
	zypper -n dup
	zypper cc -a
fi

# Gentoo
if exists emerge;then
	emerge --sync
	if interactive;then
		emerge -avuDN @world
		emerge -ac
	else
		emerge -uDN --quiet @world
		emerge -cq
	fi
	if exists eclean-dist;then eclean-dist -d;fi
	if exists eclean-pkg;then eclean-pkg -d;fi
fi

# Void Linux
if exists xbps-install;then
	xbps-install -Syu
	xbps-remove -OOoy
	if exists vkpurge;then vkpurge rm all;fi
fi

# Solus
if exists eopkg;then
	eopkg ur -y
	eopkg up -y
	eopkg rmo -y
	eopkg dc -y
fi

# Slackware
if exists slackpkg;then
	slackpkg -batch=on -default_answer=y -dialog=off update
	slackpkg -batch=on -default_answer=y -dialog=off upgrade-all
	clean_dir_contents /var/cache/packages >/dev/null
fi

# OpenWrt
if exists opkg;then
	opkg update
	clean_dir_contents /tmp/opkg-lists >/dev/null
fi

# Flatpak (system + per-user)
if exists flatpak;then
	flatpak update -y
	flatpak uninstall --unused -y
	for user_dir in /home/*;do
		[ -d "$user_dir" ] || continue
		u=$(basename "$user_dir")
		id "$u" >/dev/null 2>&1 || continue
		run_as_user "$u" flatpak --user update -y 2>/dev/null || true
		run_as_user "$u" flatpak --user uninstall --unused -y 2>/dev/null || true
	done
fi

# Snap (Ubuntu / Linux)
if exists snap;then
	snap refresh
	LANG=C snap list --all 2>/dev/null | awk '/disabled/{print $1, $3}' | while read -r s r;do
		snap remove "$s" --revision="$r"
	done
	clean_dir_contents /var/lib/snapd/cache >/dev/null
fi

# Homebrew (macOS / Linuxbrew — refuses root)
if exists brew;then
	if [ -n "$NON_ROOT_USER" ];then
		run_as_user "$NON_ROOT_USER" brew update
		run_as_user "$NON_ROOT_USER" brew upgrade
		run_as_user "$NON_ROOT_USER" brew upgrade --cask 2>/dev/null || true
		run_as_user "$NON_ROOT_USER" brew autoremove
		run_as_user "$NON_ROOT_USER" brew cleanup -s --prune=all
	else
		echo -e "${YELLOW} -> Skipping brew (cannot run as root and no non-root user found).${RESET}"
	fi
fi

# Nix (non-NixOS)
if exists nix-collect-garbage && [ ! -e /etc/NIXOS ];then
	if exists nix-channel;then nix-channel --update;fi
	if exists nix-env;then nix-env -u '*';fi
	nix-collect-garbage -d
fi

# GNU Guix
if exists guix;then
	guix pull
	guix upgrade
	guix gc -d
fi

# Containers
if exists docker && docker info >/dev/null 2>&1;then
	docker system prune -af --volumes
fi
if exists podman;then
	podman system prune -af --volumes
fi

# Language / Developer Package Managers
if exists pip3;then pip3 cache purge 2>/dev/null || true
elif exists pip;then pip cache purge 2>/dev/null || true;fi
if exists uv;then uv cache clean 2>/dev/null || true;fi
if exists conda;then conda clean -ay 2>/dev/null || true;fi
if exists mamba;then mamba clean -ay 2>/dev/null || true;fi
if exists npm;then npm update -g 2>/dev/null || true; npm cache clean -f 2>/dev/null || true;fi
if exists pnpm;then pnpm update -g 2>/dev/null || true; pnpm store prune 2>/dev/null || true;fi
if exists yarn;then yarn cache clean 2>/dev/null || true;fi
if exists bun;then bun upgrade 2>/dev/null || true; bun pm cache rm 2>/dev/null || true;fi
if exists composer;then composer self-update 2>/dev/null || true; composer cc 2>/dev/null || true;fi
if exists go;then go clean -cache -modcache 2>/dev/null || true;fi
if exists gem;then gem update 2>/dev/null || true; gem cleanup 2>/dev/null || true;fi

echo -e "\n${LIME}==========================================${RESET}"
echo -e "${LIME}      SYSTEM CLEANING COMPLETE!           ${RESET}"
echo -e "${LIME}  Disk freed: $(fmt_kb "$TOTAL_DISK_FREED_KB") | RAM cache: $(fmt_kb "$mem_reclaimed")${RESET}"
echo -e "${LIME}==========================================${RESET}"

exit 0
