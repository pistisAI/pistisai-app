import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/brand/brand_locale_rules.dart';

/// #1585: the legal templates are English. A brand that locks another locale
/// must be told at bake time, because the published privacy and terms pages
/// would otherwise be English inside a non-English product, silently.
void main() {
  group('legalLocaleWarning', () {
    test('is silent for an English brand that locks English', () {
      expect(
        legalLocaleWarning(
          brandId: 'pistisai',
          defaultLocale: 'en',
          lockLocale: true,
        ),
        isNull,
      );
    });

    test('is silent for a regional English locale', () {
      expect(
        legalLocaleWarning(
          brandId: 'pistisai',
          defaultLocale: 'en-CA',
          lockLocale: true,
        ),
        isNull,
      );
    });

    test('is silent when the brand does not lock its locale', () {
      expect(
        legalLocaleWarning(
          brandId: 'iacle',
          defaultLocale: 'fr',
          lockLocale: false,
        ),
        isNull,
      );
    });

    test('warns when a locked locale has no legal template', () {
      final warning = legalLocaleWarning(
        brandId: 'iacle',
        defaultLocale: 'fr',
        lockLocale: true,
      );
      expect(warning, isNotNull);
      expect(warning, contains('iacle'));
      expect(warning, contains('fr'));
      expect(warning, contains('privacy.html'));
      expect(warning, contains('English'));
    });

    test('reads the language out of a regional French locale', () {
      final warning = legalLocaleWarning(
        brandId: 'iacle',
        defaultLocale: 'fr-CA',
        lockLocale: true,
      );
      expect(warning, contains('fr-CA'));
    });
  });
}
