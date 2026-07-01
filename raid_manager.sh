#!/bin/bash

# ======================================================
# Script: raid_manager.sh
# Descripción: Gestión de sistemas RAID en Kali Linux
# Niveles soportados: RAID 0, 1, 5, 50, 60
# Basado en práctica de Seguridad Informática
# ======================================================

# Colores para mejor visualización
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m' # No Color

# Variables globales
RAID_DEV="/dev/md0"
MOUNT_POINT="/mnt/raid"

# ======================================================
# FUNCIONES AUXILIARES
# ======================================================

# Función para mostrar mensajes de error y salir
error_exit() {
    echo -e "${RED}[ERROR] $1${NC}" >&2
    exit 1
}

# Función para mostrar mensajes de éxito
success_msg() {
    echo -e "${GREEN}[OK] $1${NC}"
}

# Función para mostrar mensajes de información
info_msg() {
    echo -e "${BLUE}[INFO] $1${NC}"
}

# Función para mostrar mensajes de advertencia
warning_msg() {
    echo -e "${YELLOW}[WARNING] $1${NC}"
}

# Función para verificar que se ejecuta como root
check_root() {
    if [[ $EUID -ne 0 ]]; then
        error_exit "Este script debe ejecutarse como root (sudo)"
    fi
}

# Función para verificar que mdadm está instalado
check_mdadm() {
    if ! command -v mdadm &> /dev/null; then
        info_msg "Instalando mdadm..."
        apt update && apt install mdadm parted -y || error_exit "No se pudo instalar mdadm"
    fi
}

# Función para listar discos disponibles
list_disks() {
    echo -e "${CYAN}========== DISCOS DISPONIBLES ==========${NC}"
    lsblk -o NAME,SIZE,TYPE,MOUNTPOINT | grep -E "disk|part" | grep -v "loop"
    echo ""
    echo -e "${CYAN}Discos sin particiones RAID:${NC}"
    sudo fdisk -l 2>/dev/null | grep -E "Disk /dev/sd" | grep -v "loop" | cut -d: -f1
    echo ""
}

# Función para verificar que los discos existen y son válidos
validate_disks() {
    local disks=("$@")
    for disk in "${disks[@]}"; do
        if [[ ! -b "$disk" ]]; then
            error_exit "El disco $disk no existe o no es un dispositivo de bloque"
        fi
        # Verificar que no está montado
        if mount | grep -q "$disk"; then
            error_exit "El disco $disk está montado. Desmóntalo primero."
        fi
    done
}

# Función para crear particiones RAID en los discos
create_raid_partitions() {
    local disks=("$@")
    info_msg "Creando particiones RAID en discos..."
    
    for disk in "${disks[@]}"; do
        info_msg "Procesando $disk..."
        # Eliminar particiones existentes
        sudo wipefs -a "$disk" 2>/dev/null
        sudo dd if=/dev/zero of="$disk" bs=1M count=10 2>/dev/null
        
        # Crear partición usando parted
        sudo parted -s "$disk" mklabel gpt
        sudo parted -s "$disk" mkpart primary 0% 100%
        sudo parted -s "$disk" set 1 raid on
        
        info_msg "Partición creada en ${disk}1"
    done
    success_msg "Particiones RAID creadas exitosamente"
}

# Función para limpiar superbloques RAID
clean_superblocks() {
    local disks=("$@")
    info_msg "Limpiando superbloques RAID..."
    for disk in "${disks[@]}"; do
        if [[ -b "${disk}1" ]]; then
            sudo mdadm --zero-superblock "${disk}1" 2>/dev/null
            info_msg "Superbloque limpiado en ${disk}1"
        fi
    done
}

# Función para desmontar y detener RAID
clean_raid() {
    local raid_dev=$1
    if [[ -b "$raid_dev" ]]; then
        # Desmontar si está montado
        if mount | grep -q "$raid_dev"; then
            sudo umount "$raid_dev" 2>/dev/null && info_msg "RAID desmontado"
        fi
        # Detener RAID
        sudo mdadm --stop "$raid_dev" 2>/dev/null && info_msg "RAID detenido"
        sudo mdadm --remove "$raid_dev" 2>/dev/null
    fi
}

# ======================================================
# FUNCIONES DE CREACIÓN DE RAID
# ======================================================

# RAID 0: Striping
create_raid0() {
    echo -e "${CYAN}========== CREANDO RAID 0 (STRIPING) ==========${NC}"
    
    # Solicitar discos
    read -p "Número de discos para RAID 0 (mínimo 2): " num_disks
    if [[ $num_disks -lt 2 ]]; then
        error_exit "RAID 0 requiere al menos 2 discos"
    fi
    
    declare -a disks
    for ((i=0; i<$num_disks; i++)); do
        read -p "Ruta del disco $((i+1)) (ej. /dev/sdb): " disk
        disks+=("$disk")
    done
    
    validate_disks "${disks[@]}"
    create_raid_partitions "${disks[@]}"
    
    # Construir lista de particiones
    local partitions=""
    for disk in "${disks[@]}"; do
        partitions="$partitions ${disk}1"
    done
    
    # Crear RAID 0
    info_msg "Creando RAID 0 con ${#disks[@]} discos..."
    sudo mdadm --create --verbose "$RAID_DEV" --level=0 --raid-devices=${#disks[@]} $partitions || error_exit "Error al crear RAID 0"
    
    # Formatear y montar
    info_msg "Formateando RAID 0..."
    sudo mkfs.ext4 -F "$RAID_DEV" || error_exit "Error al formatear"
    
    sudo mkdir -p "$MOUNT_POINT"
    sudo mount "$RAID_DEV" "$MOUNT_POINT" || error_exit "Error al montar"
    
    # Mostrar información
    show_raid_info
}

# RAID 1: Mirroring
create_raid1() {
    echo -e "${CYAN}========== CREANDO RAID 1 (MIRRORING) ==========${NC}"
    
    # Solicitar discos activos
    read -p "Número de discos para RAID 1 (2 o más): " num_active
    if [[ $num_active -lt 2 ]]; then
        error_exit "RAID 1 requiere al menos 2 discos"
    fi
    
    declare -a active_disks
    for ((i=0; i<$num_active; i++)); do
        read -p "Ruta del disco activo $((i+1)) (ej. /dev/sdb): " disk
        active_disks+=("$disk")
    done
    
    validate_disks "${active_disks[@]}"
    create_raid_partitions "${active_disks[@]}"
    
    # Preguntar por disco spare
    read -p "¿Quieres añadir un disco spare? (s/n): " add_spare
    local spare_disk=""
    if [[ "$add_spare" == "s" ]]; then
        read -p "Ruta del disco spare (ej. /dev/sdd): " spare_disk
        if [[ -b "$spare_disk" ]]; then
            create_raid_partitions "$spare_disk"
        else
            warning_msg "Disco spare no válido, continuando sin spare"
            add_spare="n"
        fi
    fi
    
    # Construir lista de particiones activas
    local partitions=""
    for disk in "${active_disks[@]}"; do
        partitions="$partitions ${disk}1"
    done
    
    # Crear RAID 1
    info_msg "Creando RAID 1 con ${#active_disks[@]} discos activos..."
    sudo mdadm --create --verbose "$RAID_DEV" --level=1 --raid-devices=${#active_disks[@]} $partitions || error_exit "Error al crear RAID 1"
    
    # Añadir spare si se especificó
    if [[ "$add_spare" == "s" && -n "$spare_disk" ]]; then
        info_msg "Añadiendo disco spare..."
        sudo mdadm --add "$RAID_DEV" "${spare_disk}1" 2>/dev/null && success_msg "Spare añadido"
    fi
    
    # Formatear y montar
    info_msg "Formateando RAID 1..."
    sudo mkfs.ext4 -F "$RAID_DEV" || error_exit "Error al formatear"
    
    sudo mkdir -p "$MOUNT_POINT"
    sudo mount "$RAID_DEV" "$MOUNT_POINT" || error_exit "Error al montar"
    
    # Mostrar información
    show_raid_info
}

# RAID 5: Striping con Paridad
create_raid5() {
    echo -e "${CYAN}========== CREANDO RAID 5 (STRIPING CON PARIDAD) ==========${NC}"
    
    # Solicitar discos
    read -p "Número de discos para RAID 5 (mínimo 3): " num_disks
    if [[ $num_disks -lt 3 ]]; then
        error_exit "RAID 5 requiere al menos 3 discos"
    fi
    
    declare -a disks
    for ((i=0; i<$num_disks; i++)); do
        read -p "Ruta del disco $((i+1)) (ej. /dev/sdb): " disk
        disks+=("$disk")
    done
    
    validate_disks "${disks[@]}"
    create_raid_partitions "${disks[@]}"
    
    # Construir lista de particiones
    local partitions=""
    for disk in "${disks[@]}"; do
        partitions="$partitions ${disk}1"
    done
    
    # Crear RAID 5
    info_msg "Creando RAID 5 con ${#disks[@]} discos..."
    sudo mdadm --create --verbose "$RAID_DEV" --level=5 --raid-devices=${#disks[@]} $partitions || error_exit "Error al crear RAID 5"
    
    # Formatear y montar
    info_msg "Formateando RAID 5..."
    sudo mkfs.ext4 -F "$RAID_DEV" || error_exit "Error al formatear"
    
    sudo mkdir -p "$MOUNT_POINT"
    sudo mount "$RAID_DEV" "$MOUNT_POINT" || error_exit "Error al montar"
    
    # Mostrar información
    show_raid_info
}

# RAID 50: Striping de RAID 5 (NUEVO)
create_raid50() {
    echo -e "${MAGENTA}========== CREANDO RAID 50 (STRIPING DE RAID 5) ==========${NC}"
    echo -e "${YELLOW}RAID 50 requiere al menos 4 discos (2 arrays RAID5 de 2 discos cada uno)${NC}"
    echo -e "${YELLOW}Pero es RECOMENDABLE usar 6+ discos (2 arrays de 3+ discos)${NC}"
    echo ""
    
    # Solicitar discos para primer RAID5
    read -p "Número de discos para primer RAID5 (mínimo 2): " num_disks1
    if [[ $num_disks1 -lt 2 ]]; then
        error_exit "RAID5 requiere al menos 2 discos (aunque 3+ es recomendable)"
    fi
    
    declare -a disks1
    for ((i=0; i<$num_disks1; i++)); do
        read -p "Ruta del disco $((i+1)) para RAID5-1 (ej. /dev/sdb): " disk
        disks1+=("$disk")
    done
    
    # Solicitar discos para segundo RAID5
    read -p "Número de discos para segundo RAID5 (mínimo 2): " num_disks2
    if [[ $num_disks2 -lt 2 ]]; then
        error_exit "RAID5 requiere al menos 2 discos (aunque 3+ es recomendable)"
    fi
    
    declare -a disks2
    for ((i=0; i<$num_disks2; i++)); do
        read -p "Ruta del disco $((i+1)) para RAID5-2 (ej. /dev/sde): " disk
        disks2+=("$disk")
    done
    
    # Validar todos los discos
    validate_disks "${disks1[@]}" "${disks2[@]}"
    create_raid_partitions "${disks1[@]}" "${disks2[@]}"
    
    # Construir listas de particiones
    local partitions1=""
    for disk in "${disks1[@]}"; do
        partitions1="$partitions1 ${disk}1"
    done
    
    local partitions2=""
    for disk in "${disks2[@]}"; do
        partitions2="$partitions2 ${disk}1"
    done
    
    # Crear primer RAID5
    info_msg "Creando primer RAID5 (md1)..."
    sudo mdadm --create --verbose /dev/md1 --level=5 --raid-devices=${#disks1[@]} $partitions1 || error_exit "Error al crear primer RAID5"
    
    # Crear segundo RAID5
    info_msg "Creando segundo RAID5 (md2)..."
    sudo mdadm --create --verbose /dev/md2 --level=5 --raid-devices=${#disks2[@]} $partitions2 || error_exit "Error al crear segundo RAID5"
    
    # Crear RAID0 sobre los RAID5
    info_msg "Creando RAID0 sobre los RAID5 (md0)..."
    sudo mdadm --create --verbose "$RAID_DEV" --level=0 --raid-devices=2 /dev/md1 /dev/md2 || error_exit "Error al crear RAID50"
    
    # Formatear y montar
    info_msg "Formateando RAID 50..."
    sudo mkfs.ext4 -F "$RAID_DEV" || error_exit "Error al formatear"
    
    sudo mkdir -p "$MOUNT_POINT"
    sudo mount "$RAID_DEV" "$MOUNT_POINT" || error_exit "Error al montar"
    
    # Mostrar información
    show_raid_info
    
    echo -e "\n${MAGENTA}📊 RESUMEN RAID 50:${NC}"
    echo -e "  • RAID5-1: ${#disks1[@]} discos (${disks1[*]})"
    echo -e "  • RAID5-2: ${#disks2[@]} discos (${disks2[*]})"
    echo -e "  • Capacidad total: ~$(( (num_disks1-1 + num_disks2-1) * 10 ))GB (aprox)"
    echo -e "  • Tolerancia a fallos: 1 disco por sub-array RAID5"
    echo -e "  • Rendimiento: Alto (striping entre arrays) + redundancia"
}

# RAID 60: Striping de RAID 6
create_raid60() {
    echo -e "${CYAN}========== CREANDO RAID 60 (STRIPING DE RAID 6) ==========${NC}"
    echo -e "${YELLOW}RAID 60 requiere al menos 6 discos (2 arrays RAID6 de 3 discos cada uno)${NC}"
    echo -e "${YELLOW}Es RECOMENDABLE usar 8+ discos (2 arrays de 4+ discos)${NC}"
    echo ""
    
    # Solicitar discos para primer RAID6
    read -p "Número de discos para primer RAID6 (mínimo 3): " num_disks1
    if [[ $num_disks1 -lt 3 ]]; then
        error_exit "RAID6 requiere al menos 3 discos"
    fi
    
    declare -a disks1
    for ((i=0; i<$num_disks1; i++)); do
        read -p "Ruta del disco $((i+1)) para RAID6-1 (ej. /dev/sdb): " disk
        disks1+=("$disk")
    done
    
    # Solicitar discos para segundo RAID6
    read -p "Número de discos para segundo RAID6 (mínimo 3): " num_disks2
    if [[ $num_disks2 -lt 3 ]]; then
        error_exit "RAID6 requiere al menos 3 discos"
    fi
    
    declare -a disks2
    for ((i=0; i<$num_disks2; i++)); do
        read -p "Ruta del disco $((i+1)) para RAID6-2 (ej. /dev/sde): " disk
        disks2+=("$disk")
    done
    
    # Validar todos los discos
    validate_disks "${disks1[@]}" "${disks2[@]}"
    create_raid_partitions "${disks1[@]}" "${disks2[@]}"
    
    # Construir listas de particiones
    local partitions1=""
    for disk in "${disks1[@]}"; do
        partitions1="$partitions1 ${disk}1"
    done
    
    local partitions2=""
    for disk in "${disks2[@]}"; do
        partitions2="$partitions2 ${disk}1"
    done
    
    # Crear primer RAID6
    info_msg "Creando primer RAID6 (md1)..."
    sudo mdadm --create --verbose /dev/md1 --level=6 --raid-devices=${#disks1[@]} $partitions1 || error_exit "Error al crear primer RAID6"
    
    # Crear segundo RAID6
    info_msg "Creando segundo RAID6 (md2)..."
    sudo mdadm --create --verbose /dev/md2 --level=6 --raid-devices=${#disks2[@]} $partitions2 || error_exit "Error al crear segundo RAID6"
    
    # Crear RAID0 sobre los RAID6
    info_msg "Creando RAID0 sobre los RAID6 (md0)..."
    sudo mdadm --create --verbose "$RAID_DEV" --level=0 --raid-devices=2 /dev/md1 /dev/md2 || error_exit "Error al crear RAID60"
    
    # Formatear y montar
    info_msg "Formateando RAID 60..."
    sudo mkfs.ext4 -F "$RAID_DEV" || error_exit "Error al formatear"
    
    sudo mkdir -p "$MOUNT_POINT"
    sudo mount "$RAID_DEV" "$MOUNT_POINT" || error_exit "Error al montar"
    
    # Mostrar información
    show_raid_info
    
    echo -e "\n${CYAN}📊 RESUMEN RAID 60:${NC}"
    echo -e "  • RAID6-1: ${#disks1[@]} discos (${disks1[*]})"
    echo -e "  • RAID6-2: ${#disks2[@]} discos (${disks2[*]})"
    echo -e "  • Capacidad total: ~$(( (num_disks1-2 + num_disks2-2) * 10 ))GB (aprox)"
    echo -e "  • Tolerancia a fallos: 2 discos por sub-array RAID6"
    echo -e "  • Máxima redundancia: Excelente para datos críticos"
}

# ======================================================
# FUNCIONES DE GESTIÓN Y MANTENIMIENTO
# ======================================================

# Mostrar información del RAID
show_raid_info() {
    echo -e "\n${CYAN}========== INFORMACIÓN DEL RAID ==========${NC}"
    echo -e "${YELLOW}Estado del RAID:${NC}"
    cat /proc/mdstat | head -20
    
    echo -e "\n${YELLOW}Detalles del dispositivo $RAID_DEV:${NC}"
    if [[ -b "$RAID_DEV" ]]; then
        sudo mdadm --detail "$RAID_DEV" 2>/dev/null | head -30
    else
        echo "Dispositivo RAID no encontrado"
    fi
    
    # Mostrar sub-arrays si existen (RAID 50/60)
    if [[ -b /dev/md1 ]]; then
        echo -e "\n${YELLOW}Sub-array md1:${NC}"
        sudo mdadm --detail /dev/md1 2>/dev/null | head -15
    fi
    if [[ -b /dev/md2 ]]; then
        echo -e "\n${YELLOW}Sub-array md2:${NC}"
        sudo mdadm --detail /dev/md2 2>/dev/null | head -15
    fi
    
    echo -e "\n${YELLOW}Punto de montaje:${NC}"
    if mount | grep -q "$RAID_DEV"; then
        mount | grep "$RAID_DEV"
        echo -e "\n${GREEN}RAID montado en $MOUNT_POINT${NC}"
        
        # Mostrar uso de disco
        echo -e "\n${YELLOW}Uso de espacio:${NC}"
        df -h "$MOUNT_POINT" 2>/dev/null
    else
        echo "RAID no montado"
    fi
}

# Simular fallo de disco
simulate_failure() {
    echo -e "${CYAN}========== SIMULAR FALLO DE DISCO ==========${NC}"
    
    if [[ ! -b "$RAID_DEV" ]]; then
        error_exit "Dispositivo RAID $RAID_DEV no existe"
    fi
    
    # Detectar si es RAID 50/60 (tiene sub-arrays)
    local raid_level=$(sudo mdadm --detail "$RAID_DEV" 2>/dev/null | grep "Raid Level" | awk '{print $4}')
    local target_dev="$RAID_DEV"
    
    if [[ "$raid_level" == "raid0" ]] && ([[ -b /dev/md1 ]] || [[ -b /dev/md2 ]]); then
        echo -e "${YELLOW}Detectado RAID 50/60. Tienes 2 sub-arrays (md1 y md2)${NC}"
        echo "1. Simular fallo en sub-array md1"
        echo "2. Simular fallo en sub-array md2"
        echo "3. Simular fallo en RAID principal (md0)"
        read -p "Selecciona [1-3]: " sub_choice
        
        case $sub_choice in
            1) target_dev="/dev/md1" ;;
            2) target_dev="/dev/md2" ;;
            3) target_dev="$RAID_DEV" ;;
            *) warning_msg "Opción inválida, usando md0"; target_dev="$RAID_DEV" ;;
        esac
    fi
    
    # Mostrar discos en el RAID seleccionado
    echo -e "${YELLOW}Discos en $target_dev:${NC}"
    sudo mdadm --detail "$target_dev" | grep -E "active sync|spare" | head -10
    
    read -p "Ruta del disco a marcar como fallido (ej. /dev/sdb1): " failed_disk
    
    if [[ ! -b "$failed_disk" ]]; then
        error_exit "El disco $failed_disk no existe"
    fi
    
    info_msg "Marcando $failed_disk como fallido en $target_dev..."
    sudo mdadm --fail "$target_dev" "$failed_disk" && success_msg "Disco marcado como fallido"
    
    echo -e "\n${YELLOW}Estado del RAID después del fallo:${NC}"
    cat /proc/mdstat
    sudo mdadm --detail "$target_dev" | head -20
    
    echo -e "\n${YELLOW}Esperando reconstrucción (monitoriza con 'watch cat /proc/mdstat')${NC}"
}

# Añadir disco spare
add_spare_disk() {
    echo -e "${CYAN}========== AÑADIR DISCO SPARE ==========${NC}"
    
    if [[ ! -b "$RAID_DEV" ]]; then
        error_exit "Dispositivo RAID $RAID_DEV no existe"
    fi
    
    # Detectar si es RAID 50/60
    local raid_level=$(sudo mdadm --detail "$RAID_DEV" 2>/dev/null | grep "Raid Level" | awk '{print $4}')
    local target_dev="$RAID_DEV"
    
    if [[ "$raid_level" == "raid0" ]] && ([[ -b /dev/md1 ]] || [[ -b /dev/md2 ]]); then
        echo -e "${YELLOW}RAID 50/60 detectado. ¿A qué sub-array quieres añadir el spare?${NC}"
        echo "1. Sub-array md1"
        echo "2. Sub-array md2"
        read -p "Selecciona [1-2]: " sub_choice
        
        case $sub_choice in
            1) target_dev="/dev/md1" ;;
            2) target_dev="/dev/md2" ;;
            *) warning_msg "Opción inválida, usando md1"; target_dev="/dev/md1" ;;
        esac
    fi
    
    read -p "Ruta del disco a añadir como spare (ej. /dev/sde): " spare_disk
    
    if [[ ! -b "$spare_disk" ]]; then
        error_exit "El disco $spare_disk no existe"
    fi
    
    # Crear partición RAID en el spare
    create_raid_partitions "$spare_disk"
    
    info_msg "Añadiendo ${spare_disk}1 como spare a $target_dev..."
    sudo mdadm --add "$target_dev" "${spare_disk}1" && success_msg "Spare añadido correctamente"
    
    sudo mdadm --detail "$target_dev" | grep -E "active sync|spare"
}

# Remover disco fallido
remove_failed_disk() {
    echo -e "${CYAN}========== REMOVER DISCO FALLIDO ==========${NC}"
    
    if [[ ! -b "$RAID_DEV" ]]; then
        error_exit "Dispositivo RAID $RAID_DEV no existe"
    fi
    
    # Detectar si es RAID 50/60
    local raid_level=$(sudo mdadm --detail "$RAID_DEV" 2>/dev/null | grep "Raid Level" | awk '{print $4}')
    local target_dev="$RAID_DEV"
    
    if [[ "$raid_level" == "raid0" ]] && ([[ -b /dev/md1 ]] || [[ -b /dev/md2 ]]); then
        echo -e "${YELLOW}RAID 50/60 detectado. ¿De qué sub-array quieres remover el disco?${NC}"
        echo "1. Sub-array md1"
        echo "2. Sub-array md2"
        read -p "Selecciona [1-2]: " sub_choice
        
        case $sub_choice in
            1) target_dev="/dev/md1" ;;
            2) target_dev="/dev/md2" ;;
            *) warning_msg "Opción inválida, usando md1"; target_dev="/dev/md1" ;;
        esac
    fi
    
    # Mostrar discos fallidos
    echo -e "${YELLOW}Discos en $target_dev:${NC}"
    sudo mdadm --detail "$target_dev" | grep -E "failed|active sync|spare" | head -10
    
    read -p "Ruta del disco a remover (ej. /dev/sdb1): " remove_disk
    
    if [[ ! -b "$remove_disk" ]]; then
        error_exit "El disco $remove_disk no existe"
    fi
    
    info_msg "Removiendo $remove_disk de $target_dev..."
    sudo mdadm --remove "$target_dev" "$remove_disk" && success_msg "Disco removido correctamente"
}

# Limpiar y eliminar RAID
clean_raid_menu() {
    echo -e "${CYAN}========== LIMPIAR Y ELIMINAR RAID ==========${NC}"
    echo -e "${RED}¡ATENCIÓN! Esto eliminará TODOS los datos del RAID${NC}"
    
    if [[ ! -b "$RAID_DEV" ]] && [[ ! -b /dev/md1 ]] && [[ ! -b /dev/md2 ]]; then
        warning_msg "No hay dispositivos RAID activos para limpiar"
        return
    fi
    
    read -p "¿Estás seguro de continuar? (escribe 'si' para confirmar): " confirm
    if [[ "$confirm" != "si" ]]; then
        info_msg "Operación cancelada"
        return
    fi
    
    # Obtener lista de discos usados de todos los RAID posibles
    local all_disks=""
    for dev in "$RAID_DEV" /dev/md1 /dev/md2; do
        if [[ -b "$dev" ]]; then
            local disks=$(sudo mdadm --detail "$dev" 2>/dev/null | grep -E "active sync|spare" | awk '{print $NF}')
            all_disks="$all_disks $disks"
        fi
    done
    
    # Desmontar todos los RAID
    for dev in "$RAID_DEV" /dev/md1 /dev/md2; do
        if mount | grep -q "$dev"; then
            sudo umount "$dev" && info_msg "$dev desmontado"
        fi
    done
    
    # Detener todos los RAID (orden inverso)
    if [[ -b /dev/md2 ]]; then
        sudo mdadm --stop /dev/md2 && info_msg "md2 detenido"
        sudo mdadm --remove /dev/md2 2>/dev/null
    fi
    if [[ -b /dev/md1 ]]; then
        sudo mdadm --stop /dev/md1 && info_msg "md1 detenido"
        sudo mdadm --remove /dev/md1 2>/dev/null
    fi
    if [[ -b "$RAID_DEV" ]]; then
        sudo mdadm --stop "$RAID_DEV" && info_msg "$RAID_DEV detenido"
        sudo mdadm --remove "$RAID_DEV" 2>/dev/null
    fi
    
    # Limpiar superbloques de todos los discos
    for disk in $all_disks; do
        if [[ -b "$disk" ]]; then
            sudo mdadm --zero-superblock "$disk" 2>/dev/null
            info_msg "Superbloque limpiado en $disk"
        fi
    done
    
    # Eliminar directorio de montaje si existe
    if [[ -d "$MOUNT_POINT" ]]; then
        rmdir "$MOUNT_POINT" 2>/dev/null && info_msg "Directorio de montaje removido"
    fi
    
    success_msg "RAID limpiado correctamente"
}

# Guardar configuración
save_config() {
    echo -e "${CYAN}========== GUARDAR CONFIGURACIÓN ==========${NC}"
    
    if [[ ! -b "$RAID_DEV" ]] && [[ ! -b /dev/md1 ]] && [[ ! -b /dev/md2 ]]; then
        warning_msg "No hay RAID activo para guardar configuración"
        return
    fi
    
    sudo mdadm --detail --scan >> /etc/mdadm/mdadm.conf 2>/dev/null
    if [[ $? -eq 0 ]]; then
        success_msg "Configuración guardada en /etc/mdadm/mdadm.conf"
        update-initramfs -u 2>/dev/null && success_msg "Initramfs actualizado"
    else
        error_exit "Error al guardar configuración"
    fi
}

# Prueba de rendimiento
performance_test() {
    echo -e "${CYAN}========== PRUEBA DE RENDIMIENTO ==========${NC}"
    
    if [[ ! -b "$RAID_DEV" ]] || ! mount | grep -q "$RAID_DEV"; then
        error_exit "RAID no montado. Monta el RAID primero."
    fi
    
    local test_file="$MOUNT_POINT/test_file"
    
    echo -e "${YELLOW}Prueba de escritura (1GB):${NC}"
    sudo dd if=/dev/zero of="$test_file" bs=1M count=1024 conv=fdatasync 2>&1 | grep -E "copied|MB/s"
    
    # Limpiar caché para prueba de lectura precisa
    sudo sync && echo 3 > /proc/sys/vm/drop_caches
    
    echo -e "\n${YELLOW}Prueba de lectura (1GB):${NC}"
    sudo dd if="$test_file" of=/dev/null bs=1M 2>&1 | grep -E "copied|MB/s"
    
    # Limpiar archivo de prueba
    sudo rm -f "$test_file"
}

# ======================================================
# MENÚ PRINCIPAL
# ======================================================

show_menu() {
    clear
    echo -e "${CYAN}"
    echo "╔══════════════════════════════════════════════╗"
    echo "║      GESTOR DE RAID EN KALI LINUX           ║"
    echo "║           Práctica de Seguridad              ║"
    echo "╚══════════════════════════════════════════════╝"
    echo -e "${NC}"
    echo "1.  RAID 0 (Striping)"
    echo "2.  RAID 1 (Mirroring)"
    echo "3.  RAID 5 (Striping con Paridad)"
    echo "4.  RAID 50 (Striping de RAID 5)  ← NUEVO"
    echo "5.  RAID 60 (Striping de RAID 6)"
    echo "6.  Mostrar información del RAID"
    echo "7.  Simular fallo de disco"
    echo "8.  Añadir disco spare"
    echo "9.  Remover disco fallido"
    echo "10. Limpiar y eliminar RAID"
    echo "11. Guardar configuración"
    echo "12. Prueba de rendimiento"
    echo "13. Listar discos disponibles"
    echo "14. Salir"
    echo ""
    read -p "Selecciona una opción [1-14]: " choice
    echo ""
}

# ======================================================
# PROGRAMA PRINCIPAL
# ======================================================

main() {
    # Verificar privilegios
    check_root
    
    # Verificar mdadm
    check_mdadm
    
    while true; do
        show_menu
        
        case $choice in
            1) create_raid0 ;;
            2) create_raid1 ;;
            3) create_raid5 ;;
            4) create_raid50 ;;
            5) create_raid60 ;;
            6) show_raid_info ;;
            7) simulate_failure ;;
            8) add_spare_disk ;;
            9) remove_failed_disk ;;
            10) clean_raid_menu ;;
            11) save_config ;;
            12) performance_test ;;
            13) list_disks ;;
            14) 
                echo -e "${GREEN}¡Hasta luego!${NC}"
                exit 0
                ;;
            *) 
                echo -e "${RED}Opción inválida${NC}"
                sleep 1
                ;;
        esac
        
        echo ""
        read -p "Presiona Enter para continuar..."
    done
}

# Ejecutar programa principal
main
