#!/usr/bin/env bash
# shellcheck shell=bash
# =============================================================================
# Kubewekend CLI library: vagrant config
# =============================================================================
# Show, edit and change the VM settings of the Vagrantfile (CPUs, memory and box per role), the way `config` does for
# master.yaml. It describes what `vagrant up` would create; it never looks at or changes existing VMs.
# Sourced by scripts/setup.sh (never run it directly). SCRIPT_DIR, PROJECT_ROOT and the colours come from setup.sh and
# core.sh; vagrant_report.rb (next to this file) reads the machine list from the Vagrantfile.

# ---------------------------------------------------------------------------
# COMMAND: vagrant config
# ---------------------------------------------------------------------------
cmd_vagrant_config_help() {
    cat <<'EOF'
kubewekend vagrant config - Show and change the VM settings of the Vagrantfile

USAGE
  ./scripts/setup.sh vagrant config [show]
  ./scripts/setup.sh vagrant config edit
  ./scripts/setup.sh vagrant config set <master|master-join|worker> [--cpus N] [--memory MB] [--box NAME]

SUBCOMMANDS
  show                  What `vagrant up` would create: settings per role, machines, images, IPs, the boxes installed
                        on this host and the init shell (default)
  edit                  Open the Vagrantfile in $EDITOR
  set                   Change CPUs, memory (MB) and/or the box of a role in the VM_SIZES block of the Vagrantfile

ROLES
  master                The static control-plane only: k8s-master-machine (the one the others join)
  master-join           The joining masters: k8s-master-machine-1 and -2
  worker                All worker machines (k8s-worker-machine-1 to -3)

BOXES
  --box takes only a box that is installed on this host (`vagrant box list`), so `vagrant up` never has to download
  one. Add one with: vagrant box add --name NAME <file-or-url>
  The init shell uses apt and every machine logs in as SSH_USER, so use a Debian or Ubuntu box with that user.
  A new box applies to new VMs only: an existing one has to be destroyed and created again.

The summary needs SSH_USER and SSH_KEY from .env, like every Vagrant command, and a system `ruby` for the machine list.
CPUs and memory apply to a new VM on `vagrant up`, and to an existing VM on `vagrant reload`.

EXAMPLES
  ./scripts/setup.sh vagrant config
  ./scripts/setup.sh vagrant config set master --cpus 4 --memory 4096
  ./scripts/setup.sh vagrant config set master-join --cpus 2 --memory 3072
  ./scripts/setup.sh vagrant config set worker --box ubuntu/jammy64
  ./scripts/setup.sh vagrant config edit
EOF
}

vagrant_config() {
    local sub="${1:-show}"; shift || true
    case "$sub" in
        show) vagrant_config_show ;;
        edit) vagrant_config_edit ;;
        set)  vagrant_config_set "$@" ;;
        *)    cmd_vagrant_config_help ;;
    esac
}

# The Vagrantfile Vagrant would use (VAGRANT_VAGRANTFILE selects another one, as for `vagrant` itself)
_vagrantfile() { printf '%s' "$PROJECT_ROOT/${VAGRANT_VAGRANTFILE:-Vagrantfile}"; }

# One "role|cpus|memory|box|comment" line per row of the VM_SIZES block
_vagrant_sizes() {
    awk '
        /^VM_SIZES[[:space:]]*=[[:space:]]*\{/ { inside = 1; next }
        inside && /^\}/ { exit }
        inside && /^[[:space:]]*"[A-Za-z_-]+"[[:space:]]*=>/ {
            role = $0; sub(/^[[:space:]]*"/, "", role); sub(/".*/, "", role)
            cpus = ""; mem = ""; box = ""; note = ""
            if (match($0, /cpus:[[:space:]]*[0-9]+/))   { cpus = substr($0, RSTART, RLENGTH); sub(/[^0-9]*/, "", cpus) }
            if (match($0, /memory:[[:space:]]*[0-9]+/)) { mem  = substr($0, RSTART, RLENGTH); sub(/[^0-9]*/, "", mem) }
            if (match($0, /box:[[:space:]]*"[^"]*"/))   { box  = substr($0, RSTART, RLENGTH); sub(/^[^"]*"/, "", box); sub(/"$/, "", box) }
            if (index($0, "}") && index(substr($0, index($0, "}")), "#")) {
                note = substr($0, index($0, "}")); sub(/^[^#]*#[[:space:]]*/, "", note)
            }
            printf "%s|%s|%s|%s|%s\n", role, cpus, mem, box, note
        }
    ' "$1"
}

# "name|version" of every VirtualBox box installed on this host. Returns 2 without vagrant, 1 when listing fails.
_vagrant_boxes() {
    command -v vagrant >/dev/null 2>&1 || return 2
    local out
    # outside the project, so `vagrant box list` does not load the Vagrantfile (which requires SSH_KEY)
    out=$(cd / && vagrant box list 2>/dev/null) || return 1
    awk '/\(virtualbox,/ { version = $3; gsub(/[(),]/, "", version); print $1 "|" version }' <<< "$out"
}

# Host capacity (empty when it cannot be read, for example on macOS)
_host_cpus()   { nproc 2>/dev/null || true; }
_host_memory() { awk '/^MemTotal:/ { printf "%d", $2 / 1024 }' /proc/meminfo 2>/dev/null || true; }

vagrant_config_show() {
    local file
    file=$(_vagrantfile)
    [[ -f "$file" ]] || { error "Vagrantfile not found: $file"; return 1; }
    load_env
    header "Vagrant VM configuration (what \`vagrant up\` would create)"
    printf "  File: ${BOLD}%s${NC}\n" "$file"
    _vagrant_show_sizes "$file"
    _vagrant_show_machines "$file" || return 1
    _vagrant_show_boxes "$file"
}

_vagrant_show_sizes() {
    local role cpus memory box note found=false
    _sec "SETTINGS PER ROLE (change: ./scripts/setup.sh vagrant config set <master|master-join|worker>)"
    while IFS='|' read -r role cpus memory box note; do
        [[ -n "$role" ]] || continue
        found=true
        printf "  ${CYAN}%-12s${NC} %3s CPU  %6s MB  %-31s %s\n" "$role" "$cpus" "$memory" "${box:--}" "$note"
    done < <(_vagrant_sizes "$1")
    [[ "$found" == true ]] || warn "No VM_SIZES block in this Vagrantfile: the settings are written directly in the machine definitions"
}

# Machines, access, init shell and triggers, read by evaluating the Vagrantfile (no VM is touched)
_vagrant_show_machines() {
    local file="$1" report
    if ! command -v ruby >/dev/null 2>&1; then
        warn "ruby is not installed, so the machine list is not shown (the settings above are what the Vagrantfile uses)"
        return 0
    fi
    if ! report=$(ruby "$SCRIPT_DIR/lib/vagrant_report.rb" "$file" 2>&1); then
        error "The Vagrantfile did not load:"
        printf '%s\n' "$report" | sed 's/^/  /' >&2
        error "SSH_USER and SSH_KEY come from .env: ./scripts/setup.sh env init"
        return 1
    fi

    local kind name box cpus memory ip port auto user count=0 total_cpus=0 total_memory=0 users="" moves=false
    _sec "MACHINES"
    printf "  ${BOLD}%-22s %-5s %-9s %-31s %-16s %s${NC}\n" "NAME" "CPUS" "MEMORY" "IMAGE" "PRIVATE IP" "SSH PORT"
    # the unit separator keeps empty columns apart (tabs would be merged by `read`)
    while IFS=$'\037' read -r kind name box cpus memory ip port auto user; do
        [[ "$kind" == "MACHINE" ]] || continue
        [[ "$auto" == "yes" ]] && { port="$port *"; moves=true; }
        printf "  %-22s %-5s %-9s %-31s %-16s %s\n" "$name" "${cpus:--}" "${memory:+$memory MB}" "${box:--}" "${ip:--}" "${port:--}"
        count=$((count + 1))
        total_cpus=$((total_cpus + ${cpus:-0}))
        total_memory=$((total_memory + ${memory:-0}))
        [[ " $users " == *" $user "* ]] || users+="${users:+ }$user"
    done < <(printf '%s\n' "$report" | tr '\t' '\037')
    [[ "$moves" == true ]] && echo "  * Vagrant picks another port when this one is taken"
    printf "\n  All %s machines: %s CPUs, %s MB. This host: %s CPUs, %s MB.\n" "$count" "$total_cpus" "$total_memory" \
        "$(_host_cpus)" "$(_host_memory)"

    _sec "ACCESS"
    _row "SSH user"     "${users:-<SSH_USER not set>}"
    _row "SSH key"      "$HOME/.ssh/${SSH_KEY:-<SSH_KEY not set>}"

    _sec "INIT SHELL (runs when a VM is first created, and on vagrant provision)"
    printf '%s\n' "$report" | awk -F'\t' '$1 == "SHELL" { print "  " $2 }'
    printf '%s\n' "$report" | awk -F'\t' '$1 == "TRIGGER" { print "\n  Trigger " $2 ": " $3 }'
}

# The boxes installed on this host, which roles use each, and roles whose box is missing
_vagrant_show_boxes() {
    local file="$1" boxes sizes rc=0 name version used role box
    _sec "BOXES ON THIS HOST (use one: vagrant config set <role> --box NAME; add one: vagrant box add)"
    boxes=$(_vagrant_boxes) || rc=$?
    if [[ $rc -ne 0 ]]; then
        warn "Could not list the installed boxes ($([[ $rc -eq 2 ]] && echo "vagrant is not installed" || echo "vagrant box list failed"))"
        return 0
    fi
    sizes=$(_vagrant_sizes "$file")
    if [[ -z "$boxes" ]]; then
        echo "  No VirtualBox box is installed"
    else
        while IFS='|' read -r name version; do
            used=$(awk -F'|' -v b="$name" '$4 == b { print $1 }' <<< "$sizes" | paste -sd, - | sed 's/,/, /g')
            printf "  %-31s %-14s %s\n" "$name" "$version" "${used:+used by: $used}"
        done <<< "$boxes"
    fi
    while IFS='|' read -r role _ _ box _; do
        [[ -n "$box" ]] || continue
        grep -qxF -- "$box" <<< "$(cut -d'|' -f1 <<< "$boxes")" || \
            warn "$role uses box \"$box\", which is not installed: vagrant up would try to download it"
    done <<< "$sizes"
}

vagrant_config_edit() {
    local file
    file=$(_vagrantfile)
    [[ -f "$file" ]] || { error "Vagrantfile not found: $file"; return 1; }
    ${EDITOR:-vi} "$file"
    if command -v ruby >/dev/null 2>&1 && ! ruby -c "$file" >/dev/null; then
        warn "The Vagrantfile has a syntax error (above): fix it before running vagrant"
        return 1
    fi
}

# Usage: vagrant_config_set <master|master-join|worker> [--cpus N] [--memory MB] [--box NAME]   (a role is one row)
vagrant_config_set() {
    local role="${1:-}" usage="Usage: ./scripts/setup.sh vagrant config set <master|master-join|worker> [--cpus N] [--memory MB] [--box NAME]"
    shift || true
    case "$role" in
        master|master-join|worker) ;;
        master_join) error "master_join is now called master-join"; return 1 ;;
        *) error "$usage"; return 1 ;;
    esac
    local cpus="" memory="" box=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --cpus|--memory|--box)
                [[ $# -ge 2 && -n "$2" ]] || { error "$1 needs a value"; return 1; }
                case "$1" in --cpus) cpus="$2" ;; --memory) memory="$2" ;; --box) box="$2" ;; esac
                shift 2 ;;
            *) error "Unknown option: $1 (only --cpus, --memory and --box)"; return 1 ;;
        esac
    done
    [[ -n "$cpus$memory$box" ]] || { error "Give --cpus, --memory and/or --box"; return 1; }
    _vagrant_check_values "$cpus" "$memory" || return 1
    if [[ -n "$box" ]]; then _vagrant_check_box "$box" || return 1; fi

    local file before after tmp
    file=$(_vagrantfile)
    [[ -f "$file" ]] || { error "Vagrantfile not found: $file"; return 1; }
    before=$(_vagrant_sizes "$file")
    if ! grep -qE "^$role\|[0-9]+\|[0-9]+\|" <<< "$before" || { [[ -n "$box" ]] && ! grep -qE "^$role\|[0-9]+\|[0-9]+\|[^|]+\|" <<< "$before"; }; then
        error "No complete \"$role\" row in the VM_SIZES block of $file: edit it with ./scripts/setup.sh vagrant config edit"
        return 1
    fi

    tmp=$(mktemp)
    awk -v target="$role" -v cpus="$cpus" -v mem="$memory" -v box="$box" '
        /^VM_SIZES[[:space:]]*=[[:space:]]*\{/ { inside = 1 }
        inside && /^\}/ { inside = 0 }
        inside && /^[[:space:]]*"[A-Za-z_-]+"[[:space:]]*=>/ {
            role = $0; sub(/^[[:space:]]*"/, "", role); sub(/".*/, "", role)
            if (role == target) {
                if (cpus != "") sub(/cpus:[[:space:]]*[0-9]+/, "cpus: " cpus)
                if (mem  != "") sub(/memory:[[:space:]]*[0-9]+/, "memory: " mem)
                if (box  != "") sub(/box:[[:space:]]*"[^"]*"/, "box: \"" box "\"")
            }
        }
        { print }
    ' "$file" > "$tmp"
    if command -v ruby >/dev/null 2>&1 && ! ruby -c "$tmp" >/dev/null; then
        rm -f "$tmp"
        error "The change would break the Vagrantfile: nothing was written"
        return 1
    fi
    after=$(_vagrant_sizes "$tmp")

    if [[ "$before" == "$after" ]]; then
        rm -f "$tmp"
        info "Nothing to change: $role already has these values"
        return 0
    fi
    # writing into the file keeps its permissions; keep a missing final newline missing, so only the row changes
    if [[ -n "$(tail -c1 "$file")" ]]; then
        printf '%s' "$(cat "$tmp")" > "$file"
    else
        cat "$tmp" > "$file"
    fi
    rm -f "$tmp"
    info "Updated $file"
    printf "  %-12s %s\n" "$role" "$(_vagrant_row "$before" "$role")"
    printf "  %-12s %s\n" "  ->" "$(_vagrant_row "$after" "$role")"
    echo ""
    info "New VMs get this on vagrant up."
    if [[ -n "$cpus$memory" ]]; then
        info "Existing VM, CPUs and memory: ./scripts/setup.sh vagrant reload <machine>"
    fi
    if [[ -n "$box" ]]; then
        warn "An existing VM keeps its old image. To rebuild it (this deletes the VM and its data):"
        warn "  ./scripts/setup.sh vagrant destroy <machine>, then vagrant up <machine>"
    fi
}

# "N CPU / M MB / box" of one role in _vagrant_sizes output
_vagrant_row() { awk -F'|' -v r="$2" '$1 == r { print $2 " CPU / " $3 " MB / " $4 }' <<< "$1"; }

# Accept only a box installed on this host, so `vagrant up` never depends on downloading it
_vagrant_check_box() {
    local box="$1" boxes names rc=0
    if [[ ! "$box" =~ ^[A-Za-z0-9._/-]+$ ]]; then
        error "Not a box name: $box"
        return 1
    fi
    boxes=$(_vagrant_boxes) || rc=$?
    if [[ $rc -ne 0 ]]; then
        error "Cannot list the installed boxes (is vagrant installed?), so --box is not accepted"
        return 1
    fi
    names=$(cut -d'|' -f1 <<< "$boxes" | sort -u)
    grep -qxF -- "$box" <<< "$names" && return 0
    error "Box \"$box\" is not installed on this host. Installed boxes:"
    printf '%s\n' "${names:-(none)}" | sed 's/^/    /' >&2
    error "Add it first: vagrant box add --name $box <file-or-url>"
    return 1
}

# Reject values that are not whole numbers or are clearly in the wrong unit; warn when they exceed the host
_vagrant_check_values() {
    local cpus="$1" memory="$2" host
    if [[ -n "$cpus" && ! "$cpus" =~ ^[1-9][0-9]*$ ]]; then
        error "--cpus must be a whole number of 1 or more, not: $cpus"
        return 1
    fi
    if [[ -n "$memory" ]]; then
        if [[ ! "$memory" =~ ^[1-9][0-9]*$ ]] || [[ $memory -lt 512 ]]; then
            error "--memory is a whole number of MB, at least 512 (4 GB = 4096), not: $memory"
            return 1
        fi
    fi
    host=$(_host_cpus)
    [[ -n "$cpus" && -n "$host" && $cpus -gt $host ]] && warn "$cpus CPUs per VM is more than this host has ($host)"
    host=$(_host_memory)
    [[ -n "$memory" && -n "$host" && $memory -gt $host ]] && warn "$memory MB per VM is more than this host has ($host MB)"
    return 0
}
