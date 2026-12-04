import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'daemon_settings_screen.dart';
import 'connection_status_screen.dart';
import 'pricing_screen.dart';
import '../avatar/avatar_customization_screen.dart';
import '../desktop/file_operations_screen.dart';
import '../avatar/achievements_screen.dart';
import 'debug_settings_screen.dart';

// Individual category screens
import 'general_settings_screen.dart';
import 'appearance_settings_screen.dart';
import 'connection_settings_screen.dart';
import 'device_mesh_settings_screen.dart';
import '../avatar/avatar_settings_screen.dart';
import 'desktop_settings_screen.dart';
import 'about_settings_screen.dart';
import 'vision_settings_screen.dart';
import 'bookkeeping_screen.dart';
import 'knowledge_settings_screen.dart';
import 'egress_ledger_screen.dart';
import 'llm_provider_settings_screen.dart';
import '../../config/app_config.dart';

// This file contains the route configuration for the settings screens,
// which will be lazy-loaded to improve initial application performance.
//
// NOTE: The main /settings route that used UnifiedSettingsScreen has been removed.
// Settings navigation is now integrated into the sidebar (Config, Debug, Logs branches).
// These routes remain for deep linking and direct access to specific settings categories.

final settingsRoutes = [
  // Settings category routes (for deep linking)
  GoRoute(
    path: '/settings/general',
    name: 'settings-general',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building GeneralSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const GeneralSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/appearance',
    name: 'settings-appearance',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building AppearanceSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const AppearanceSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/connection',
    name: 'settings-connection',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building ConnectionSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const ConnectionSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/device-mesh',
    name: 'settings-device-mesh',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building DeviceMeshSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const DeviceMeshSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/avatar',
    name: 'settings-avatar',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building AvatarSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const AvatarSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/desktop',
    name: 'settings-desktop',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building DesktopSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const DesktopSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/about',
    name: 'settings-about',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building AboutSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const AboutSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/daemon',
    name: 'daemon-settings',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building DaemonSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const DaemonSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/connection-status',
    name: 'connection-status',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building ConnectionStatusScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const ConnectionStatusScreen(),
      );
    },
  ),

  GoRoute(
    path: '/upgrade',
    name: 'pricing',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building PricingScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const PricingScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/avatar/customization',
    name: 'avatar-customization',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building AvatarCustomizationScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const AvatarCustomizationScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/desktop/files',
    name: 'desktop-file-operations',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building FileOperationsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const FileOperationsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/achievements',
    name: 'settings-achievements',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building AchievementsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const AchievementsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/vision',
    name: 'settings-vision',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building VisionSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const VisionSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/knowledge',
    name: 'settings-knowledge',
    pageBuilder: (context, state) {
      return MaterialPage(
        key: state.pageKey,
        child: const KnowledgeSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/egress-ledger',
    name: 'settings-egress-ledger',
    pageBuilder: (context, state) {
      return MaterialPage(
        key: state.pageKey,
        child: const EgressLedgerScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/bookkeeping',
    name: 'settings-bookkeeping',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building BookkeepingScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const BookkeepingScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/llm',
    name: 'settings-llm',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building LLMProviderSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const LLMProviderSettingsScreen(),
      );
    },
  ),

  GoRoute(
    path: '/settings/debug',
    name: 'settings-debug',
    pageBuilder: (context, state) {
      AppConfig.verboseLog('[Router] Building DebugSettingsScreen');
      return MaterialPage(
        key: state.pageKey,
        child: const DebugSettingsScreen(),
      );
    },
  ),
];
