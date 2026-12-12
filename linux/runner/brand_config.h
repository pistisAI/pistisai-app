#ifndef BRAND_CONFIG_H_
#define BRAND_CONFIG_H_

/* Window title, binary name, application id and desktop file name. The
 * Linux CMake build reads BRAND_BINARY_NAME / BRAND_APPLICATION_ID /
 * BRAND_DESKTOP_FILE_NAME from the matching brand_config.cmake so the
 * installed artifacts carry the brand, not the upstream product name
 * (#1586). The Windows Inno Setup script reads BRAND_EXE_NAME from the
 * matching brand.iss include.
 */
#define BRAND_WINDOW_TITLE "Pistisai"
#define BRAND_BINARY_NAME "pistisai"
#define BRAND_APPLICATION_ID "app.pistisai.pistisai"
#define BRAND_DESKTOP_FILE_NAME "pistisai.desktop"

#endif
