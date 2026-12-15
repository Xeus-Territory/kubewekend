#!/usr/bin/env bash
# shellcheck shell=bash
# =============================================================================
# Kubewekend CLI library: config show
# =============================================================================
# The master.yaml and worker.yaml summary tables printed by `config show` and `config worker-show`.
# Sourced by scripts/setup.sh (never run it directly). Functions only: nothing here runs until main() calls it.
# PROJECT_ROOT, HOST_VARS_DIR and the other path variables come from setup.sh; colours and info/warn/error from core.sh.

# ---------------------------------------------------------------------------
# config show: master.yaml summary table
# ---------------------------------------------------------------------------
config_show_master() {
    local file="$HOST_VARS_DIR/master.yaml"
    [[ -f "$file" ]] || { error "File not found: $file"; return 1; }

    header "Master Node Configuration"
    printf "  File: ${BOLD}%s${NC}\n" "$file"

    local kind k3s rke2 util
    kind=$(_yblock "kindCluster" "$file")
    k3s=$( _yblock "k3sCluster"  "$file")
    rke2=$(_yblock "rke2Cluster" "$file")
    util=$(_yblock "utilities"   "$file")

    # ---- KIND CLUSTER -------------------------------------------------------
    _sec "KIND CLUSTER"

    local k_net k_lb k_ing k_gw k_fwd
    k_net=$( echo "$kind" | _ysub "networking"       2)
    k_lb=$(  echo "$kind" | _ysub "loadbalancer"     2)
    k_ing=$( echo "$kind" | _ysub "ingress"          2)
    k_gw=$(  echo "$kind" | _ysub "apigateway"       2)
    k_fwd=$( echo "$kind" | _ysub "networkForwarding" 2)

    local k_image k_cni k_proxy k_pod k_svc k_dis_cni
    k_image=$(   echo "$kind"  | _yval "image")
    k_cni=$(     echo "$k_net" | _yval "cni")
    k_proxy=$(   echo "$k_net" | _yval "kubeProxyMode")
    k_pod=$(     echo "$k_net" | _yval "podSubnet")
    k_svc=$(     echo "$k_net" | _yval "serviceSubnet")
    k_dis_cni=$( echo "$k_net" | _yval "disableDefaultCNI")

    local k_lb_en k_lb_type k_lb_cidr k_ing_en k_ing_cls k_gw_en k_gw_cls k_fwd_en
    k_lb_en=$(  echo "$k_lb"  | _yval "enable")
    k_lb_type=$(echo "$k_lb"  | _yval "type")
    k_lb_cidr=$(echo "$k_lb"  | _yval "cidr")
    k_ing_en=$( echo "$k_ing" | _yval "enable")
    k_ing_cls=$(echo "$k_ing" | _yval "class")
    k_gw_en=$(  echo "$k_gw"  | _yval "enable")
    k_gw_cls=$( echo "$k_gw"  | _yval "class")
    k_fwd_en=$( echo "$k_fwd" | _yval "enable")

    # Traefik dashboard: ingress.traefik.dashboard; Gateway API CRDs: apigateway.crd
    local k_dash k_dash_en k_dash_host k_crd k_crd_install k_crd_ver
    k_dash=$(       echo "$k_ing"  | _ysub "traefik" 4 | _ysub "dashboard" 6)
    k_dash_en=$(    echo "$k_dash" | _yval "enable")
    k_dash_host=$(  echo "$k_dash" | _yval "host")
    k_crd=$(        echo "$k_gw"   | _ysub "crd" 4)
    k_crd_install=$(echo "$k_crd"  | _yval "install")
    k_crd_ver=$(    echo "$k_crd"  | _yval "version")

    _row "Node Image"          "$k_image"
    _row "Pod Subnet"          "$k_pod"
    _row "Service Subnet"      "$k_svc"
    _row "CNI"                 "$k_cni  (disable default: $k_dis_cni)"
    _row "kube-proxy Mode"     "$k_proxy"
    _row "Load Balancer"       "$(_badge "$k_lb_en" "$k_lb_type")"
    [[ "$k_lb_type" == "metallb" ]] && \
        _row "  LB IP Pool"    "$k_lb_cidr"
    _row "Ingress"             "$(_badge "$k_ing_en" "$k_ing_cls")"
    _row "  Dashboard"         "$(_badge "$k_dash_en" "$k_dash_host")"
    _row "API Gateway"         "$(_badge "$k_gw_en" "$k_gw_cls")"
    _row "  Gateway API CRDs"  "$(_badge "$k_crd_install" "$k_crd_ver")"
    _row "Network Forwarding"  "$(_badge "$k_fwd_en")"

    # ---- K3S CLUSTER --------------------------------------------------------
    _sec "K3S CLUSTER"

    local k3_ha k3_ds k3_cni k3_lb k3_lb_pool k3_ing k3_ing_dash
    k3_ha=$(      echo "$k3s"    | _ysub "highAvailability" 2)
    k3_ds=$(      echo "$k3_ha"  | _ysub "dataStorage"      4)
    k3_cni=$(     echo "$k3s"    | _ysub "cni"              2)
    k3_lb=$(      echo "$k3s"    | _ysub "loadBalancer"     2)
    k3_lb_pool=$( echo "$k3_lb"  | _ysub "ippool"           4)
    k3_ing=$(     echo "$k3s"    | _ysub "ingress"          2)
    # Traefik options live under ingress.traefik (dashboard, gateway, ports, allowCrossNamespace)
    local k3_trf k3_gw k3_gw_crd gw_en crd_install crd_ver
    k3_trf=$(     echo "$k3_ing" | _ysub "traefik"          4)
    k3_ing_dash=$(echo "$k3_trf" | _ysub "dashboard"        6)
    k3_gw=$(      echo "$k3_trf" | _ysub "gateway"          6)
    k3_gw_crd=$(  echo "$k3_gw"  | _ysub "crd"              8)
    gw_en=$(      echo "$k3_gw"     | _yval "enable")
    crd_install=$(echo "$k3_gw_crd" | _yval "install")
    crd_ver=$(    echo "$k3_gw_crd" | _yval "version")

    local version ha_db_type cni_type lb_en lb_type lb_cidr
    local ing_en ing_cls dash_en dash_host labels tlssans
    version=$(    echo "$k3s"         | _yval "version")
    ha_db_type=$( echo "$k3_ds"       | _yval "type")
    cni_type=$(   echo "$k3_cni"      | _yval "type")
    lb_en=$(      echo "$k3_lb"       | _yval "enable")
    lb_type=$(    echo "$k3_lb"       | _yval "type")
    lb_cidr=$(    echo "$k3_lb_pool"  | _yval "cidr")
    ing_en=$(     echo "$k3_ing"      | _yval "enable")
    ing_cls=$(    echo "$k3_ing"      | _yval "class")
    dash_en=$(    echo "$k3_ing_dash" | _yval "enable")
    dash_host=$(  echo "$k3_ing_dash" | _yval "host")
    labels=$(     echo "$k3s"         | _ysub "nodeLabels" 2 | _ylist)
    tlssans=$(    echo "$k3s"         | _ysub "tlsSANs"    2 | _ylist)

    _row "Version"          "$version"
    # HA is not a master.yaml switch: `k3s ha-setup` + the inventory groups decide the control-plane count
    _row "High Availability" "datastore: $ha_db_type (used by \`k3s ha-setup\`; nodes from inventory)"
    _row "CNI"              "$cni_type"
    _row "Load Balancer"    "$(_badge "$lb_en" "$lb_type")"
    [[ "$lb_type" == "metallb" ]] && \
        _row "  LB IP Pool"    "$lb_cidr"
    _row "Ingress"          "$(_badge "$ing_en" "$ing_cls")"
    _row "  Dashboard"      "$(_badge "$dash_en" "$dash_host")"
    _row "  Gateway API"    "$(_badge "$gw_en" "traefik provider, CRDs: $( [[ "$crd_install" == "true" ]] && echo "${crd_ver:-?}" || echo "not installed")")"
    _row "Node Labels"      "$labels"
    _row "TLS SANs"         "$tlssans"

    # ---- RKE2 CLUSTER --------------------------------------------------------
    _sec "RKE2 CLUSTER"

    local rk_ha rk_ds rk_cni rk_lb rk_lb_pool rk_ing
    rk_ha=$(      echo "$rke2"    | _ysub "highAvailability" 2)
    rk_ds=$(      echo "$rk_ha"  | _ysub "dataStorage"      4)
    rk_cni=$(     echo "$rke2"    | _ysub "cni"              2)
    rk_lb=$(      echo "$rke2"    | _ysub "loadBalancer"     2)
    rk_lb_pool=$( echo "$rk_lb"  | _ysub "ippool"           4)
    rk_ing=$(     echo "$rke2"    | _ysub "ingress"          2)

    local version ha_db_type cni_type lb_en lb_type lb_cidr
    local ing_en ing_cls labels tlssans
    version=$(    echo "$rke2"         | _yval "version")
    ha_db_type=$( echo "$rk_ds"       | _yval "type")
    cni_type=$(   echo "$rk_cni"      | _yval "type")
    lb_en=$(      echo "$rk_lb"       | _yval "enable")
    lb_type=$(    echo "$rk_lb"       | _yval "type")
    lb_cidr=$(    echo "$rk_lb_pool"  | _yval "cidr")
    ing_en=$(     echo "$rk_ing"      | _yval "enable")
    ing_cls=$(    echo "$rk_ing"      | _yval "class")
    labels=$(     echo "$rke2"         | _ysub "nodeLabels" 2 | _ylist)
    tlssans=$(    echo "$rke2"         | _ysub "tlsSANs"    2 | _ylist)

    _row "Version"          "$version"
    # HA is not a master.yaml switch: `rke2 ha-setup` + the inventory groups decide the control-plane count
    _row "High Availability" "datastore: $ha_db_type (used by \`rke2 ha-setup\`; nodes from inventory)"
    _row "CNI"              "$cni_type"
    _row "Load Balancer"    "$(_badge "$lb_en" "$lb_type")"
    [[ "$lb_type" == "metallb" ]] && \
        _row "  LB IP Pool"    "$lb_cidr"
    _row "Ingress"          "$(_badge "$ing_en" "$ing_cls")"
    _row "Node Labels"      "$labels"
    _row "TLS SANs"         "$tlssans"

    # ---- UTILITIES ----------------------------------------------------------
    # One row per tag of UTILITY_REGISTRY (scripts/lib/utilities.sh); `config --list utils` shows every option with its value
    local u_ing u_gw u_cm u_dash u_stor u_sec u_git u_ext u_security u_mon u_svcmesh
    local u_metrics u_scaling u_idp u_objstore u_operator
    u_ing=$(     echo "$util" | _ysub "ingressTestDeployment"    2)
    u_gw=$(      echo "$util" | _ysub "apiGatewayTestDeployment" 2)
    u_cm=$(      echo "$util" | _ysub "certmanager"              2)
    u_dash=$(    echo "$util" | _ysub "dashboard"                2)
    u_stor=$(    echo "$util" | _ysub "storage"                  2)
    u_sec=$(     echo "$util" | _ysub "secretManagement"         2)
    u_git=$(     echo "$util" | _ysub "gitops"                   2)
    u_ext=$(     echo "$util" | _ysub "extensions"               2)
    u_security=$(echo "$util" | _ysub "security"                 2)
    u_mon=$(     echo "$util" | _ysub "monitoring"               2)
    u_svcmesh=$( echo "$util" | _ysub "serviceMesh"              2)
    u_metrics=$( echo "$util" | _ysub "metricsServer"            2)
    u_scaling=$( echo "$util" | _ysub "scaling"                  2)
    u_idp=$(     echo "$util" | _ysub "idp"                      2)
    u_objstore=$(echo "$util" | _ysub "objectStorage"            2)
    u_operator=$(echo "$util" | _ysub "operator"                 2)

    local ing_en2 ing_host gw_en gw_host cm_en
    local dash_en2 dash_type
    local stor_en stor_type stor_test stor_test_en stor_csi csi_en csi_nfs csi_cosi
    local git_en git_type git_kargo
    local ext_en ext_reloader ext_eso ext_reflector ext_sealed
    local sec_en sec_type
    local security_en policy_en policy_type
    local mon_en mon_sc mon_parts mon_part
    local svcmesh_en
    local ms_en ms_tls
    local scaling_en keda_en idp_en crossplane_en
    local os_en os_type os_host
    local op_en pg_en pg_demo osr_en osr_demo
    ing_en2=$(    echo "$u_ing"      | _yval "enable")
    ing_host=$(   echo "$u_ing"      | _yval "host")
    gw_en=$(      echo "$u_gw"       | _yval "enable")
    gw_host=$(    echo "$u_gw"       | _yval "host")
    cm_en=$(      echo "$u_cm"       | _yval "enable")
    dash_en2=$(   echo "$u_dash"     | _yval "enable")
    dash_type=$(  echo "$u_dash"     | _yval "type")
    stor_en=$(    echo "$u_stor"     | _yval "enable")
    stor_type=$(  echo "$u_stor"     | _yval "type")
    stor_test=$(  echo "$u_stor"     | _ysub "test" 4)
    stor_test_en=$(echo "$stor_test" | _yval "enable")
    stor_csi=$(   echo "$u_stor"     | _ysub "csi" 4)
    csi_en=$(     echo "$stor_csi"   | _yval "enable")
    csi_nfs=$(    echo "$stor_csi"   | _yval "nfs")
    csi_cosi=$(   echo "$stor_csi"   | _yval "cosi")
    sec_en=$(     echo "$u_sec"      | _yval "enable")
    sec_type=$(   echo "$u_sec"      | _yval "type")
    git_en=$(     echo "$u_git"      | _yval "enable")
    git_type=$(   echo "$u_git"      | _yval "type")
    git_kargo=$(  echo "$u_git"      | _ysub "kargo" 4 | _yval "enable")
    ext_en=$(     echo "$u_ext"      | _yval "enable")
    ext_reloader=$(echo "$u_ext" | _ysub "reloader" 4 | _yval "enable")
    ext_eso=$(echo "$u_ext" | _ysub "externalsecrets" 4 | _yval "enable")
    ext_reflector=$(echo "$u_ext"| _ysub "reflector" 4 | _yval "enable")
    ext_sealed=$(echo "$u_ext"   | _ysub "sealedsecrets" 4 | _yval "enable")
    security_en=$(echo "$u_security" | _yval "enable")
    policy_en=$(echo "$u_security" | _ysub "policy" 4 | _yval "enable")
    policy_type=$(echo "$u_security" | _ysub "policy" 4 | _yval "type")
    mon_en=$(     echo "$u_mon"      | _yval "enable")
    # Enabled parts of the LGTM stack, and the one StorageClass shared by every PVC (empty = cluster default)
    mon_parts=""
    for mon_part in prometheus grafana apm logging tracing profiling alertmanager; do
        if [[ "$(echo "$u_mon" | _ysub "$mon_part" 4 | _yval "enable")" == "true" ]]; then
            mon_parts+="${mon_parts:+, }$mon_part"
        fi
    done
    mon_sc=$(     echo "$u_mon"      | _yval "storageClassName")
    svcmesh_en=$( echo "$u_svcmesh"  | _yval "enable")
    ms_en=$(      echo "$u_metrics"  | _yval "enable")
    ms_tls=$(     echo "$u_metrics"  | _yval "kubeletInsecureTLS")
    scaling_en=$( echo "$u_scaling"  | _yval "enable")
    keda_en=$(    echo "$u_scaling"  | _ysub "keda" 4 | _yval "enable")
    idp_en=$(     echo "$u_idp"      | _yval "enable")
    crossplane_en=$(echo "$u_idp"    | _ysub "crossplane" 4 | _yval "enable")
    os_en=$(      echo "$u_objstore" | _yval "enable")
    os_type=$(    echo "$u_objstore" | _yval "type")
    # The S3 host sits under the selected store: garage.s3API.host or seaweedfs.s3.host
    case "$os_type" in
        garage)    os_host=$(echo "$u_objstore" | _ysub "garage"    4 | _ysub "s3API" 6 | _yval "host") ;;
        seaweedfs) os_host=$(echo "$u_objstore" | _ysub "seaweedfs" 4 | _ysub "s3"    6 | _yval "host") ;;
        *)         os_host="" ;;
    esac
    op_en=$(      echo "$u_operator" | _yval "enable")
    pg_en=$(      echo "$u_operator" | _ysub "postgresql" 4 | _yval "enable")
    pg_demo=$(    echo "$u_operator" | _ysub "postgresql" 4 | _ysub "demo" 6 | _yval "enable")
    osr_en=$(     echo "$u_operator" | _ysub "opensearch" 4 | _yval "enable")
    osr_demo=$(   echo "$u_operator" | _ysub "opensearch" 4 | _ysub "demo" 6 | _yval "enable")

    _sec "UTILITIES — TEST DEPLOYMENTS"
    _row "Ingress Test"       "$(_badge "$ing_en2"  "$(echo "$u_ing" | _yval "ingressClass") → $ing_host")"
    _row "API Gateway Test"   "$(_badge "$gw_en"    "$(echo "$u_gw" | _yval "gatewayClass") → $gw_host")"
    # Runs with the `storage` tag (needs utilities.storage.enable); the PVC uses the StorageClass named after storage.type
    _row "Storage Test (PVC)" "$(_badge "$stor_test_en" "RWO 2Gi on $stor_type → ns $(echo "$stor_test" | _yval "namespace")")"

    _sec "UTILITIES — CLUSTER SERVICES"
    _row "Cert-Manager"       "$(_badge "$cm_en")"
    _row "Dashboard"          "$(_badge "$dash_en2" "$dash_type")"
    _row "Storage"            "$(_badge "$stor_en"  "$stor_type")"
    _row "  CSI drivers"      "$(_badge "$csi_en"   "${csi_en:+nfs: $csi_nfs, cosi: $csi_cosi}")"
    _row "Object Storage"     "$(_badge "$os_en"    "$os_type → $os_host")"
    _row "Secret Management"  "$(_badge "$sec_en"   "$sec_type")"
    _row "Extensions"         "$(_badge "$ext_en" "externalsecrets: $ext_eso, sealedsecrets: $ext_sealed, reloader: $ext_reloader, reflector: $ext_reflector")"

    _sec "UTILITIES — GITOPS & SECURITY"
    _row "GitOps"             "$(_badge "$git_en"   "$git_type")"
    _row "  Kargo"            "$(_badge "$git_kargo")"
    _row "Security"           "$(_badge "$security_en")"
    _row "  Security (Policy)"  "$(_badge "$policy_en" "$policy_type")"

    _sec "UTILITIES — OBSERVABILITY & NETWORKING"
    _row "Monitoring (LGTM)"  "$(_badge "$mon_en"     "${mon_parts:-none}")"
    _row "  StorageClass"     "${mon_sc:-cluster default}"
    _row "Service Mesh"       "$(_badge "$svcmesh_en" "istio (sidecar + ambient)")"

    _sec "UTILITIES — SCALING & PLATFORM"
    _row "Metrics Server"     "$(_badge "$ms_en"      "${ms_tls:+kubelet insecure TLS: $ms_tls}")"
    _row "Scaling"            "$(_badge "$scaling_en")"
    _row "  KEDA"             "$(_badge "$keda_en")"
    _row "IDP"                "$(_badge "$idp_en")"
    _row "  Crossplane"       "$(_badge "$crossplane_en")"
    _row "Operators"          "$(_badge "$op_en")"
    _row "  PostgreSQL (CNPG)" "$(_badge "$pg_en"      "${pg_demo:+demo: $pg_demo}")"
    _row "  OpenSearch"       "$(_badge "$osr_en"     "${osr_demo:+demo: $osr_demo}")"

    echo ""
    printf "  ${YELLOW}Tip:${NC} use --raw to see the full file, or 'config edit' to modify.\n\n"
}

# ---------------------------------------------------------------------------
# config worker-show: worker.yaml summary table
# ---------------------------------------------------------------------------
config_show_worker() {
    local file="$HOST_VARS_DIR/worker.yaml"
    [[ -f "$file" ]] || { error "File not found: $file"; return 1; }

    header "Worker Node Configuration"
    printf "  File: ${BOLD}%s${NC}\n" "$file"

    local k3s rke2
    k3s=$(_yblock "k3sCluster" "$file")
    rke2=$(_yblock "rke2Cluster" "$file")

    _sec "K3S AGENT"

    local version labels taints
    version=$(echo "$k3s" | _yval "version")
    labels=$( echo "$k3s" | _ysub "nodeLabels" 2 | _ylist)
    taints=$( echo "$k3s" | _ysub "nodeTaints" 2 | _ylist)

    _row "Version"     "$version"
    _row "Node Labels" "$labels"
    _row "Node Taints" "$taints"

    _sec "RKE2 AGENT"

    local version labels taints
    version=$(echo "$rke2" | _yval "version")
    labels=$( echo "$rke2" | _ysub "nodeLabels" 2 | _ylist)
    taints=$( echo "$rke2" | _ysub "nodeTaints" 2 | _ylist)

    _row "Version"     "$version"
    _row "Node Labels" "$labels"
    _row "Node Taints" "$taints"

    echo ""
    printf "  ${YELLOW}Tip:${NC} use --raw to see the full file, or 'config worker-edit' to modify.\n\n"
}
