import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/di/locator.dart';
import 'package:pistisai/services/hardware/hardware_capability_service.dart';

/// The hardware check is registered in the service locator (#1077), so
/// every caller shares one instance and its cached answer.
void main() {
  setUp(() async => serviceLocator.reset());
  tearDown(() async => serviceLocator.reset());

  test('registers one shared HardwareCapabilityService', () {
    registerHardwareCapabilityService();
    registerHardwareCapabilityService(); // safe to call twice

    expect(serviceLocator.isRegistered<HardwareCapabilityService>(), isTrue);
    expect(
      identical(
        serviceLocator.get<HardwareCapabilityService>(),
        serviceLocator.get<HardwareCapabilityService>(),
      ),
      isTrue,
    );
  });

  test('works without a ProviderDiscoveryService', () async {
    registerHardwareCapabilityService();

    final result =
        await serviceLocator.get<HardwareCapabilityService>().check();

    // Harness-first: either unsupported platform, or whatever loopback
    // harness answered. Never invent sufficient from host RAM alone.
    expect(result.capability, isNot(LocalModelCapability.sufficient));
  });
}
