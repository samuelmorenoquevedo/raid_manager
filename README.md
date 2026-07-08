# 🛡️ RAID Manager para Kali Linux

Script en Bash para la gestión de sistemas RAID en entornos de pruebas de seguridad informática. Soporta los niveles RAID 0, 1, 5, 50 y 60.

![Bash](https://img.shields.io/badge/Shell-Bash-4EAA25?style=flat&logo=gnu-bash)
![Kali](https://img.shields.io/badge/OS-Kali_Linux-557C94?style=flat&logo=kali-linux)
![License](https://img.shields.io/badge/License-MIT-green)

---

## 📋 Tabla de Contenidos
- [Características](#-características)
- [Requisitos Previos](#-requisitos-previos)
- [Instalación](#-instalación)
- [Guía de Uso](#-guía-de-uso)
- [Niveles RAID Soportados](#-niveles-raid-soportados)
- [Gestión y Mantenimiento](#-gestión-y-mantenimiento)
- [Ejemplos de Comandos Rápidos](#-ejemplos-de-comandos-rápidos)
- [Precauciones](#-precauciones)
- [Licencia](#-licencia)

---

## ✨ Características
- **Creación de RAID**: 0, 1, 5, 50 y 60.
- **Gestión de discos**: Añadir discos *spare*, simular fallos y remover discos dañados.
- **Información detallada**: Estado del RAID, rendimiento y configuración.
- **Pruebas de rendimiento**: Medición de velocidad de lectura/escritura.
- **Colores en la salida**: Para una mejor legibilidad.

---

## 📦 Requisitos Previos
- **Sistema operativo**: Kali Linux (o cualquier distribución basada en Debian).
- **Privilegios**: `root` o `sudo`.
- **Herramientas**: `mdadm` (se instalará automáticamente si no está presente).

> [!IMPORTANT]
> **Los discos que uses no deben contener datos importantes**, ya que el script los formateará y eliminará particiones existentes.

---

## 🚀 Instalación

1. **Clona el repositorio** (o descarga el script directamente):
   ```bash
   git clone https://github.com/tu-usuario/raid-manager.git
   cd raid-manager
   ```

2. **Haz ejecutable el script**:
   ```bash
   chmod +x raid_manager.sh
   ```

3. **Ejecuta como root**:
   ```bash
   sudo ./raid_manager.sh
   ```

---

## 🕹️ Guía de Uso

Al ejecutar el script, verás un menú interactivo con las siguientes opciones:

```
╔══════════════════════════════════════════════╗
║      GESTOR DE RAID EN KALI LINUX           ║
║           Práctica de Seguridad              ║
╚══════════════════════════════════════════════╝
1.  RAID 0 (Striping)
2.  RAID 1 (Mirroring)
3.  RAID 5 (Striping con Paridad)
4.  RAID 50 (Striping de RAID 5)  ← NUEVO
5.  RAID 60 (Striping de RAID 6)
6.  Mostrar información del RAID
7.  Simular fallo de disco
8.  Añadir disco spare
9.  Remover disco fallido
10. Limpiar y eliminar RAID
11. Guardar configuración
12. Prueba de rendimiento
13. Listar discos disponibles
14. Salir
```

**Selecciona un número** y sigue las instrucciones en pantalla.

---

## 🧩 Niveles RAID Soportados

| Nivel | Descripción | Discos Mínimos |
|-------|-------------|----------------|
| **RAID 0** | *Striping*: mejora el rendimiento, sin redundancia. | 2 |
| **RAID 1** | *Mirroring*: redundancia exacta, tolerancia a fallos. | 2 |
| **RAID 5** | *Striping con paridad distribuida*: equilibrio entre rendimiento y redundancia. | 3 |
| **RAID 50** | *Striping de RAID 5*: combina rendimiento y redundancia en múltiples sub-arrays. | 4 (2+2) |
| **RAID 60** | *Striping de RAID 6*: máxima redundancia con doble paridad. | 6 (3+3) |

> [!NOTE]
> **RAID 50 y 60** son configuraciones anidadas. El script crea dos sub-arrays (md1 y md2) y luego los combina en un RAID 0 (md0).

---

## ⚙️ Gestión y Mantenimiento

### `6. Mostrar información del RAID`
Muestra el estado detallado del RAID, incluyendo sub-arrays y punto de montaje.

### `7. Simular fallo de disco`
Marca un disco como *failed* para probar la redundancia del sistema.

### `8. Añadir disco spare`
Permite agregar un disco de repuesto que se active automáticamente si otro falla.

### `9. Remover disco fallido`
Elimina un disco dañado del array para poder reemplazarlo físicamente.

### `10. Limpiar y eliminar RAID`
Detiene el RAID, elimina los superbloques y libera los discos. **¡Irreversible!**

### `11. Guardar configuración`
Actualiza `/etc/mdadm/mdadm.conf` y regenera el initramfs para que el RAID persista tras reinicios.

### `12. Prueba de rendimiento`
Realiza pruebas de lectura/escritura de 1 GB para evaluar el rendimiento del RAID.

### `13. Listar discos disponibles`
Muestra todos los discos del sistema para identificar los que puedes usar.

---

## 🔍 Ejemplos de Comandos Rápidos

Aunque el script es interactivo, estos son ejemplos de los comandos principales que ejecuta:

| Acción | Comando Equivalente |
|--------|----------------------|
| Crear RAID 0 con 2 discos | `mdadm --create /dev/md0 --level=0 --raid-devices=2 /dev/sdb1 /dev/sdc1` |
| Ver estado del RAID | `cat /proc/mdstat` |
| Simular fallo en /dev/sdb1 | `mdadm --fail /dev/md0 /dev/sdb1` |
| Añadir disco spare | `mdadm --add /dev/md0 /dev/sdd1` |
| Guardar configuración | `mdadm --detail --scan >> /etc/mdadm/mdadm.conf` |

---

## ⚠️ Precauciones

1. **Respaldos**: Asegura tus datos antes de manipular discos.
2. **Discos exclusivos**: No uses discos con sistemas de archivos o particiones importantes.
3. **Root**: El script debe ejecutarse con `sudo` o como usuario `root`.
4. **No anidar alertas**: No coloques bloques de alerta dentro de otros elementos.

> [!CAUTION]
> **La opción 10 (Limpiar y eliminar RAID) borra todos los datos de los discos seleccionados. No hay vuelta atrás.**

---

## 📜 Licencia

Este proyecto está bajo la Licencia MIT. Puedes usarlo, modificarlo y distribuirlo libremente.

---

**Desarrollado para prácticas de Seguridad Informática en Kali Linux.**
