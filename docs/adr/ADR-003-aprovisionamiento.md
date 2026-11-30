# ADR-003 · Aprovisionamiento del laboratorio

Propuesto por P3 el 29 de noviembre de 2026.

## Contexto

El laboratorio se reparte entre un anfitrión Debian y dos Windows. Debe poder recrear VM Debian 13 y Windows Server 2025 con la memoria, redes internas y direcciones del inventario. La PC1 orquesta los tres equipos y Ansible configura los servicios después del arranque.

## Opciones consideradas

| Opción | Reproducibilidad | Operación en los tres anfitriones |
|---|---|---|
| Vagrant con VirtualBox | Un `Vagrantfile` declara las VM; las boxes aportan los sistemas base y Vagrant guarda la relación con cada VM en `.vagrant/` | Mismo proveedor en Debian y Windows; selección por anfitrión desde el inventario |
| Scripts con VBoxManage | Pueden crear las mismas VM, pero deben implementar importación, estado, redes y reconciliación | Mismo hipervisor, con más código para mantener consistencia tras fallos y reconstrucciones |
| Packer y boxes propias | Permite fijar el contenido de la imagen a partir de una ISO | Añade compilación y distribución de imágenes; sigue haciendo falta un mecanismo de arranque y configuración |

## Decisión

Usar Vagrant con VirtualBox para el ciclo local. El código de P1 traduce el inventario a VM, NIC y discos. Las boxes verificadas en PC3 fueron Debian `202510.26.0` y Windows Server `2607.0.0`. La creación de recursos de Azure se administra con OpenTofu y su propio estado. P3 defiende la decisión y verifica su operación en Córdoba.

## Consecuencias

La primera descarga de una box puede ser larga. Tras registrarla, Vagrant reutiliza la imagen local y los clones enlazados. En PC3, `ben-cor-gw01` arrancó con Debian y se configuró como nodo de control. La VM de Windows superó el bloqueo UEFI al probar con una CPU virtual local. El cambio de inventario y el tiempo de reconstrucción de Windows quedan pendientes de confirmar con P1.

## Fuentes

- [Boxes de Vagrant](https://developer.hashicorp.com/vagrant/docs/boxes)
- [Proveedor VirtualBox de Vagrant](https://developer.hashicorp.com/vagrant/docs/providers/virtualbox)
