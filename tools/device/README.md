# Herramientas de prueba en dispositivo Android real (`pulse-device`)

CLI ligero en Python (sin dependencias externas) usado para instalar y probar **Pulse** en un teléfono Android real a través de un túnel autenticado.

> **Seguridad:** Nunca subas tu `config.json` real, tokens ni `relay_secret` al repositorio. Copia `config.example.json` a `~/.config/om-device/config.json` con tus propias credenciales locales.

## Uso

```bash
chmod +x tools/device/pulse-device
./tools/device/pulse-device status
./tools/device/pulse-device install ruta/a/pulse.apk
./tools/device/pulse-device launch --app pulse
./tools/device/pulse-device screenshot captura.png
./tools/device/pulse-device perf --app pulse
./tools/device/pulse-device logcat --app pulse
./tools/device/pulse-device tap 360 1445
./tools/device/pulse-device longpress 190 1445 1500
./tools/device/pulse-device stop --app pulse
```

## Validación local sin CI

Ejecuta `tools/ci/check_local.sh` teniendo Godot `4.7.2` en `GODOT` (o en `/tmp/godot/Godot_v4.7.2-stable_linux.x86_64`) para validar todos los scripts GDScript y `tests/test_biosim.gd`.
