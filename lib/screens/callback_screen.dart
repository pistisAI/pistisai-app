import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import '../utils/web_interop_stub.dart'
    if (dart.library.html) '../utils/web_interop.dart';
import '../di/locator.dart' as di;
import '../services/auth_service.dart';
import '../services/theme_provider.dart';
import '../services/platform_adapter.dart';
import '../config/app_config.dart';

// Callback forwarding flag key - must match router.dart
const _callbackForwardedKey = 'callback_forwarded';

/// Authentication callback screen that processes authentication results with unified theming
///
/// Requirements:
/// - 8.1: Apply unified theme system to all UI elements
/// - 8.2: Display appropriate loading and status messages
/// - 8.3: Handle authentication callbacks consistently across all platforms
/// - 8.4: Display error messages clearly if authentication fails
/// - 8.5: Redirect to appropriate screen when authentication completes
/// - 13.1-13.3: Responsive design for mobile, tablet, desktop
/// - 14.1-14.6: Accessibility features
class CallbackScreen extends StatefulWidget {
  const CallbackScreen({super.key, this.queryParams = const {}});

  final Map<String, String> queryParams;

  @override
  State<CallbackScreen> createState() => _CallbackScreenState();
}

class _CallbackScreenState extends State<CallbackScreen> {
  String _statusMessage = 'Processing authentication...';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    AppConfig.verboseLog(' [CallbackScreen] initState called');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppConfig.verboseLog(' [CallbackScreen] postFrameCallback triggered');
      _processCallback();
    });
  }

  void _updateStatus(String message) {
    if (mounted) {
      setState(() {
        _statusMessage = message;
        _errorMessage = null;
      });
    }
  }

  void _showError(String message) {
    if (mounted) {
      setState(() {
        _errorMessage = message;
      });
    }
  }

  /// Wait for authentication state to become true with timeout and retry logic
  /// Returns true if authentication state becomes true, false otherwise
  Future<bool> _waitForAuthenticationState(
    AuthService authService, {
    int maxAttempts = 3,
    Duration attemptTimeout = const Duration(seconds: 5),
  }) async {
    AppConfig.verboseLog(
      '[CallbackScreen] Waiting for authentication state (max $maxAttempts attempts)...',
    );
    AppConfig.verboseLog(
      '[CallbackScreen] Current auth state before wait: ${authService.isAuthenticated.value}',
    );

    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      AppConfig.verboseLog(
        '[CallbackScreen] Auth state check attempt $attempt/$maxAttempts',
      );

      // Wait for auth state to become true or timeout
      final startTime = DateTime.now();
      while (DateTime.now().difference(startTime) < attemptTimeout) {
        final currentAuthState = authService.isAuthenticated.value;
        if (currentAuthState) {
          final elapsedMs = DateTime.now().difference(startTime).inMilliseconds;
          AppConfig.verboseLog(
            '[CallbackScreen] SUCCESS: Authentication state changed to true after ${elapsedMs}ms',
          );
          AppConfig.verboseLog(
              '[CallbackScreen] Auth state before: false, after: true');
          return true;
        }
        await Future.delayed(const Duration(milliseconds: 100));
      }

      final currentAuthState = authService.isAuthenticated.value;
      AppConfig.verboseLog(
        '[CallbackScreen] Attempt $attempt timed out after ${attemptTimeout.inSeconds}s',
      );
      AppConfig.verboseLog('[CallbackScreen] Auth state: $currentAuthState');

      // If not the last attempt, wait a bit before retrying
      if (attempt < maxAttempts) {
        AppConfig.verboseLog('[CallbackScreen] Waiting 500ms before retry...');
        await Future.delayed(const Duration(milliseconds: 500));
      }
    }

    AppConfig.verboseLog(
      '[CallbackScreen] FAILED: Authentication state not verified after $maxAttempts attempts',
    );
    AppConfig.verboseLog(
      '[CallbackScreen] Final auth state: ${authService.isAuthenticated.value}',
    );
    return false;
  }

  /// Clear the callback forwarded flag from sessionStorage
  void _clearCallbackForwardedFlag() {
    if (kIsWeb) {
      try {
        window.sessionStorage.removeItem(_callbackForwardedKey);
        AppConfig.verboseLog(
          '[CallbackScreen] Cleared callback forwarded flag from sessionStorage',
        );
      } catch (e) {
        AppConfig.verboseLog(
          '[CallbackScreen] Error clearing callback forwarded flag: $e',
        );
      }
    }
  }

  /// Clear callback parameters from URL
  void _clearCallbackParametersFromUrl() {
    if (kIsWeb) {
      try {
        final currentUrl = window.location.href;
        final uri = Uri.parse(currentUrl);

        // Remove callback parameters (code, state, error, cf_jwt, token)
        final cleanParams = Map<String, String>.from(uri.queryParameters)
          ..remove('code')
          ..remove('state')
          ..remove('error')
          ..remove('error_description')
          ..remove('cf_jwt')
          ..remove('token');

        // Build clean URL
        final cleanUri = uri.replace(
          queryParameters: cleanParams.isEmpty ? null : cleanParams,
        );

        AppConfig.verboseLog(
            '[CallbackScreen] Clearing callback parameters from URL');
        window.history.replaceState(null, document.title, cleanUri.toString());
      } catch (e) {
        AppConfig.verboseLog(
            '[CallbackScreen] Error clearing callback parameters: $e');
      }
    }
  }

  /// Categorize error and return user-friendly message
  Map<String, String> _categorizeError(Object error) {
    final errorString = error.toString().toLowerCase();

    if (errorString.contains('session persistence') ||
        errorString.contains('database') ||
        errorString.contains('postgresql')) {
      return {
        'type': 'session_persistence_failed',
        'message':
            'Authentication failed: Unable to create session. Please check your connection and try again.',
      };
    } else if (errorString.contains('client initialization failed') ||
        errorString.contains('bridge not available')) {
      return {
        'type': 'client_not_ready',
        'message':
            'Authentication failed: Service not ready. Please refresh the page and try again.',
      };
    } else if (errorString.contains('timeout') ||
        errorString.contains('timed out')) {
      return {
        'type': 'timeout',
        'message':
            'Authentication failed: Request timed out. Please check your connection and try again.',
      };
    } else if (errorString.contains('invalid_grant') ||
        errorString.contains('expired')) {
      return {
        'type': 'invalid_grant',
        'message':
            'Authentication failed: Authorization code expired. Please try logging in again.',
      };
    } else if (errorString.contains('network') ||
        errorString.contains('connection')) {
      return {
        'type': 'network_error',
        'message':
            'Authentication failed: Network error. Please check your connection and try again.',
      };
    } else {
      return {
        'type': 'unexpected_error',
        'message':
            'Authentication failed: An unexpected error occurred. Please try again.',
      };
    }
  }

  /// Verify that authenticated services are loaded
  /// Returns true if services are loaded or if we should proceed anyway
  bool _verifyAuthenticatedServicesLoaded(AuthService authService) {
    // For now, we'll assume services are loaded if auth state is true
    // In the future, we could add a specific flag in AuthService to track this
    final servicesLoaded = authService.isAuthenticated.value;
    AppConfig.verboseLog(
      '[CallbackScreen] Authenticated services loaded: $servicesLoaded',
    );
    return servicesLoaded;
  }

  Future<void> _processCallback() async {
    try {
      AppConfig.verboseLog(
          '[CallbackScreen] ===== CALLBACK PROCESSING START =====');
      AppConfig.verboseLog('[CallbackScreen] _processCallback started');

      _updateStatus('Initializing authentication...');

      final authService = context.read<AuthService>();
      AppConfig.verboseLog(
          '[CallbackScreen] AuthService obtained from context');
      AppConfig.verboseLog(
        '[CallbackScreen] Initial auth state: ${authService.isAuthenticated.value}',
      );

      // For desktop platforms, the callback route should not be used
      // Desktop authentication is handled internally by the auth service
      if (!kIsWeb) {
        AppConfig.verboseLog(
          '[CallbackScreen] Desktop platform detected - callback route not needed',
        );
        AppConfig.verboseLog(
          '[CallbackScreen] Checking current authentication state and redirecting',
        );
        AppConfig.verboseLog(
          '[CallbackScreen] Auth state: ${authService.isAuthenticated.value}',
        );

        if (mounted) {
          if (authService.isAuthenticated.value) {
            AppConfig.verboseLog(
              '[CallbackScreen] User already authenticated, redirecting to home',
            );
            context.go('/');
          } else {
            AppConfig.verboseLog(
              '[CallbackScreen] User not authenticated, redirecting to login',
            );
            context.go('/login');
          }
        }
        return;
      }

      // Check if user is already authenticated - if so, just redirect to home
      if (authService.isAuthenticated.value) {
        AppConfig.verboseLog(
          '[CallbackScreen] User already authenticated, skipping callback processing',
        );
        AppConfig.verboseLog('[CallbackScreen] Redirecting to home');
        if (mounted) {
          context.go('/');
        }
        return;
      }

      final routeParams = widget.queryParams;
      final hasRouteCallbackParams = routeParams.containsKey('code') ||
          routeParams.containsKey('state') ||
          routeParams.containsKey('error');

      AppConfig.verboseLog('[CallbackScreen] Route params: $routeParams');
      AppConfig.verboseLog(
        '[CallbackScreen] Has callback params: $hasRouteCallbackParams',
      );

      // Check if this is a callback URL using route params
      final isCallbackUrl = hasRouteCallbackParams;
      AppConfig.verboseLog(
        '[CallbackScreen] Is callback URL: $isCallbackUrl (route params present: $hasRouteCallbackParams)',
      );

      if (!isCallbackUrl) {
        // Hash-fragment OAuth callbacks may not expose route params to the Flutter router
        // But if we are here, we should probably wait for auth state or redirect
        AppConfig.verboseLog(
            '[CallbackScreen] No explicit callback params found, checking auth state...');
      }

      // Web platform - process the callback normally
      AppConfig.verboseLog(
          '[CallbackScreen] Web platform - processing callback');
      AppConfig.verboseLog(
        '[CallbackScreen] Auth state before callback: ${authService.isAuthenticated.value}',
      );

      _updateStatus('Verifying authentication...');

      // Trigger the auth provider to handle the redirect callback
      // The provider internally uses onLoad() to parse the URL and exchange tokens
      // Pass the full callback URL: go_router may not surface `cf_jwt`/
      // `token` as route params, and without a URL the provider just checks
      // for an already-stored token, which a new user does not have (#852).
      final params = widget.queryParams.isNotEmpty
          ? widget.queryParams
          : Uri.base.queryParameters;
      final callbackUrl = params.isEmpty
          ? Uri.base.toString()
          : Uri.base.replace(queryParameters: params).toString();
      final success =
          await authService.handleCallback(callbackUrl: callbackUrl);
      AppConfig.verboseLog(
          '[CallbackScreen] handleCallback returned: $success');

      if (mounted) {
        if (success) {
          // Wait for authentication state to be properly set and session persisted
          // This replaces the arbitrary 300ms delay with proper state verification
          AppConfig.verboseLog(
            '[CallbackScreen] Callback successful, waiting for session persistence...',
          );

          _updateStatus('Creating session...');

          final authStateVerified = await _waitForAuthenticationState(
            authService,
            maxAttempts:
                10, // Increased to 10 to allow for slower session creation/timeouts (50s total)
            attemptTimeout: const Duration(seconds: 5),
          );

          if (!mounted) return;

          if (authStateVerified) {
            AppConfig.verboseLog(
              '[CallbackScreen] Authentication state verified successfully',
            );

            _updateStatus('Loading services...');

            // Verify authenticated services are loaded
            final servicesLoaded = _verifyAuthenticatedServicesLoaded(
              authService,
            );

            if (servicesLoaded) {
              AppConfig.verboseLog(
                '[CallbackScreen] SUCCESS: Authentication and services verified',
              );
              AppConfig.verboseLog('[CallbackScreen] Redirecting to home');

              // Clear the callback forwarded flag now that processing is complete
              _clearCallbackForwardedFlag();

              // Strip cf_jwt/token/etc. from the browser URL *before* navigating.
              // The web redirect treats live callback params in Uri.base as a new
              // callback, so leaving them here bounces a successful sign-in back
              // to /callback until GoRouter hits its redirect limit (#852).
              _clearCallbackParametersFromUrl();

              // Use pushReplacement to clear the callback URL from history
              AppConfig.verboseLog(
                '[CallbackScreen] ===== CALLBACK PROCESSING COMPLETE =====',
              );
              context.pushReplacement('/');
            } else {
              AppConfig.verboseLog(
                '[CallbackScreen] ERROR: Authenticated services not loaded after successful auth',
              );
              _clearCallbackForwardedFlag();
              _clearCallbackParametersFromUrl();

              if (mounted) {
                _showError(
                  'Authentication succeeded but services failed to load. Please try again.',
                );
                AppConfig.verboseLog(
                  '[CallbackScreen] Redirecting to login due to service load failure',
                );
                // Delay to show error message
                await Future.delayed(const Duration(seconds: 2));
                if (mounted) {
                  context.go('/login?login_error=services_load_failed');
                }
              }
            }
          } else {
            AppConfig.verboseLog(
              '[CallbackScreen] ERROR: Authentication state not verified after callback success',
            );
            AppConfig.verboseLog(
              '[CallbackScreen] Reason: Auth state did not become true within timeout',
            );
            _clearCallbackForwardedFlag();
            _clearCallbackParametersFromUrl();

            if (mounted) {
              _showError(
                'Authentication timed out. Session may not have been created. Please try again.',
              );
              AppConfig.verboseLog(
                '[CallbackScreen] Redirecting to login due to auth state timeout',
              );
              // Delay to show error message
              await Future.delayed(const Duration(seconds: 2));
              if (mounted) {
                context.go('/login?login_error=auth_state_timeout');
              }
            }
          }
        } else {
          AppConfig.verboseLog(
              '[CallbackScreen] ERROR: Authentication callback failed');
          AppConfig.verboseLog(
            '[CallbackScreen] Reason: authService.handleCallback() returned false',
          );
          _clearCallbackForwardedFlag();
          _clearCallbackParametersFromUrl();

          if (mounted) {
            _showError(
              'Authentication failed. Please try logging in again.',
            );
            AppConfig.verboseLog(
              '[CallbackScreen] Redirecting to login due to callback failure',
            );
            // Delay to show error message
            await Future.delayed(const Duration(seconds: 2));
            if (mounted) {
              context.go('/login?login_error=callback_failed');
            }
          }
        }
      }
    } catch (e, stackTrace) {
      AppConfig.verboseLog('[CallbackScreen] ERROR: Processing exception: $e');
      AppConfig.verboseLog('[CallbackScreen] Stack trace: $stackTrace');

      // Clear callback parameters and flags on error
      _clearCallbackForwardedFlag();
      _clearCallbackParametersFromUrl();

      if (mounted) {
        // Show comprehensive error message based on error type
        final errorInfo = _categorizeError(e);
        AppConfig.verboseLog(
            '[CallbackScreen] Error type: ${errorInfo['type']}');

        _showError(errorInfo['message']!);
        AppConfig.verboseLog(
            '[CallbackScreen] Redirecting to login due to exception');
        AppConfig.verboseLog(
            '[CallbackScreen] ===== CALLBACK PROCESSING FAILED =====');

        // Delay to show error message
        await Future.delayed(const Duration(seconds: 3));

        if (mounted) {
          // Redirect to login with error parameter (using login_error to avoid triggering callback detection loop)
          context.go(
              '/login?login_error=${Uri.encodeComponent(errorInfo['type']!)}');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Get theme and platform services
    // Watch ThemeProvider to rebuild when theme changes
    context.watch<ThemeProvider>();
    // Read from the service locator, not the widget tree: main.dart only
    // adds this provider when DI has registered it, and pumping this screen
    // in isolation otherwise throws ProviderNotFoundException (#852).
    final platformAdapter = di.serviceLocator.get<PlatformAdapter>();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    // Determine screen size for responsive layout
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;
    final isTablet = screenWidth >= 600 && screenWidth < 1024;

    // Calculate responsive padding
    final horizontalPadding = isMobile ? 24.0 : (isTablet ? 48.0 : 64.0);
    final verticalPadding = isMobile ? 32.0 : (isTablet ? 48.0 : 64.0);

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: verticalPadding,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isMobile ? double.infinity : 500,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // App logo or icon
                  Icon(
                    Icons.lock_outline,
                    size: isMobile ? 64 : 80,
                    color: colorScheme.primary,
                    semanticLabel: 'Authentication in progress',
                  ),
                  SizedBox(height: isMobile ? 24 : 32),

                  // Title
                  Text(
                    'Authentication',
                    style: textTheme.headlineMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                    semanticsLabel: 'Authentication screen',
                  ),
                  SizedBox(height: isMobile ? 16 : 24),

                  // Status message or error
                  if (_errorMessage != null) ...[
                    // Error display
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: colorScheme.error,
                            size: 24,
                            semanticLabel: 'Error',
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onErrorContainer,
                              ),
                              semanticsLabel: 'Error: $_errorMessage',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // Loading indicator
                    platformAdapter.buildLoadingIndicator(
                      size: isMobile ? 48 : 56,
                      color: colorScheme.primary,
                    ),
                    SizedBox(height: isMobile ? 16 : 24),
                    Text(
                      _statusMessage,
                      style: textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),

                    // Status message
                    Text(
                      _statusMessage,
                      style: textTheme.bodyLarge?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.8),
                      ),
                      textAlign: TextAlign.center,
                      semanticsLabel: 'Status: $_statusMessage',
                    ),
                  ],

                  SizedBox(height: isMobile ? 24 : 32),

                  // Additional info
                  Text(
                    'Please wait while we complete your authentication...',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
