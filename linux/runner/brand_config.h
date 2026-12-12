#ifndef BRAND_CONFIG_H_
#define BRAND_CONFIG_H_

/* Window title, binary name, icon basename, application id and desktop
 * file name. The Linux CMake build reads BRAND_BINARY_NAME /
 * BRAND_APPLICATION_ID / BRAND_DESKTOP_FILE_NAME / BRAND_ICON_NAME from
 * the matching brand_config.cmake so the installed artifacts — and the
 * pixmaps / hicolor paths the GTK runner looks up at startup — carry the
 * brand, not the upstream product name (#1586, #1592). The Windows Inno
 * Setup script reads BRAND_EXE_NAME from the matching brand.iss include.
 */
#define BRAND_WINDOW_TITLE "Pistisai"
#define BRAND_BINARY_NAME "pistisai"
#define BRAND_ICON_NAME "pistisai"
#define BRAND_APPLICATION_ID "app.pistisai.pistisai"
#define BRAND_DESKTOP_FILE_NAME "pistisai.desktop"

#endif
