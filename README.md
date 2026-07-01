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
