# Duelo 3D — Prototipo Móvil v2 (Godot 4)

Versión v2 centrada en **jugabilidad fluida en celular**, cámara estable sin mareos, cooldowns exactos que se reinician correctamente, poderes con VFX/animaciones/SFX mejorados y selector de **Calidad Gráfica (BAJA / MEDIA / ALTA)**.

## Novedades de esta v2
- **Cámara estable sin mareo (`scripts/camera_rig.gd`):**
  - Se eliminó el giro brusco de 180° al cruzarse con el rival y el zoom agresivo.
  - Sigue principalmente al jugador (el rival solo tira levemente con tope), siempre desde el lado `+Z` mirando hacia `-Z`, así el joystick **nunca invierte direcciones**.
  - Zona muerta de zoom (`8.9 m` fijo hasta `6.2 m` de separación; máximo `10.9 m`) con suavizado exponencial independiente de FPS y micro-shake en `h_offset`/`v_offset`.
- **Contadores de botones exactos y sin atascos (`scripts/skill_button.gd` + `fighter.gd`):**
  - `J` (Golpe / Combo 3 fases): **`1.0 s`**
  - `ESQ` (Dash con estela fantasma e invulnerabilidad): **`3.0 s`**
  - `K` (Orbe de plasma guiado): **`3.5 s`**
  - `L` (Nova expansiva con carga y pilar de luz): **`5.0 s`**
  - Hitstop controlado por reloj real (`Time.get_ticks_msec()`), nunca congela los cooldowns.
  - Corrección del estado `is_held` al deshabilitar botones en Godot, redibujo exacto a `0.0` con pulso de **LISTO** y `reset_cooldown_ui()` al iniciar/reiniciar ronda.
- **Poderes, VFX, animaciones y sonidos:**
  - Curvas de animación por fases (anticipación → impacto → recuperación) con giro de torso y cabeza, capa dinámica y auras en el suelo visibles incluso sin sombras.
  - `vfx_manager.gd`: tajos arqueados (`J`), orbe con núcleo/halo/estela/auto-guiado (`K`), esfera de carga + pilar de luz + doble onda expansiva (`L`), siluetas fantasma (`ESQ`) y chispas radiales.
  - `audio_sfx.gd`: 18 efectos procedurales en memoria (`swing_1/2/heavy`, `hit_finisher`, `orb_cast`, `orb_explode`, `nova_charge`, `nova_boom`, `evade`, `ready`, fanfarrias, etc.).
- **Selector de calidad en caliente (`BAJA` / `MEDIA` / `ALTA`):**
  - Cambiable desde la pantalla inicial o desde `PAUSA (II) -> CALIDAD`, ajustando `scaling_3d_scale`, `MSAA`, sombras, `glow`, `mesh_lod_threshold` y densidad de partículas.

## Cómo subirlo a GitHub y distribuir el APK fácilmente
1. Crea un repositorio en GitHub y sube los archivos de esta carpeta (ya incluye `.gitignore` para no subir `.godot/` ni builds pesados al historial de Git).
2. En tu PC con **Godot 4**, abre `project.godot`, configura **Proyecto → Exportar → Android** y exporta tu archivo `duelo3d-v2.apk`.
3. En GitHub entra a **Releases → Draft a new release**, crea un tag (ej. `v0.2.0`), adjunta `duelo3d-v2.apk` y publícalo: cualquiera podrá descargarlo e instalarlo en un toque desde el celular.
