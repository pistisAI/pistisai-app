import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/tailscale_dns_name.dart';

/// The shape `tailscale status --json` actually returns (captured from a Linux
/// 1.106 daemon): `Self.DNSName` is the FQDN with a trailing dot, and the
/// tailnet suffix is a top-level field, never `Self.TailnetName` (#1569).
Map<String, dynamic> _livePayload() => <String, dynamic>{
      'BackendState': 'Running',
      'Self': <String, dynamic>{
        'HostName': 'right-pc',
        'DNSName': 'right-pc.tail5d7400.ts.net.',
        'TailscaleIPs': <String>['100.94.112.119'],
      },
      'MagicDNSSuffix': 'tail5d7400.ts.net',
      'CurrentTailnet': <String, dynamic>{
        'Name': 'christopher.maltais@gmail.com',
        'MagicDNSSuffix': 'tail5d7400.ts.net',
        'MagicDNSEnabled': true,
      },
    };

void main() {
  group('magicDnsNameFromStatus', () {
    test('returns Self.DNSName without the trailing dot', () {
      expect(magicDnsNameFromStatus(_livePayload()), 'right-pc.tail5d7400.ts.net');
    });

    test('falls back to HostName plus the top-level suffix', () {
      final payload = _livePayload();
      (payload['Self'] as Map<String, dynamic>).remove('DNSName');
      payload.remove('CurrentTailnet');

      expect(magicDnsNameFromStatus(payload), 'right-pc.tail5d7400.ts.net');
    });

    test('uses the CurrentTailnet suffix when the top-level one is absent', () {
      final payload = _livePayload();
      (payload['Self'] as Map<String, dynamic>).remove('DNSName');
      payload.remove('MagicDNSSuffix');

      expect(magicDnsNameFromStatus(payload), 'right-pc.tail5d7400.ts.net');
    });

    test('never uses the tailnet display name as a suffix', () {
      // On a personal tailnet CurrentTailnet.Name is an email address.
      final payload = <String, dynamic>{
        'Self': <String, dynamic>{'HostName': 'right-pc'},
        'CurrentTailnet': <String, dynamic>{
          'Name': 'christopher.maltais@gmail.com',
        },
      };

      expect(magicDnsNameFromStatus(payload), isNull);
    });

    test('does not append a suffix to an already qualified hostname', () {
      final payload = _livePayload();
      (payload['Self'] as Map<String, dynamic>)
        ..remove('DNSName')
        ..['HostName'] = 'right-pc.tail5d7400.ts.net';

      expect(magicDnsNameFromStatus(payload), 'right-pc.tail5d7400.ts.net');
    });

    test('treats the placeholder values as unknown', () {
      final payload = <String, dynamic>{
        'Self': <String, dynamic>{
          'HostName': 'unknown',
          'DNSName': 'unknown',
        },
        'MagicDNSSuffix': 'tail5d7400.ts.net',
      };

      expect(magicDnsNameFromStatus(payload), isNull);
    });

    test('returns null without a Self node', () {
      expect(magicDnsNameFromStatus(<String, dynamic>{}), isNull);
      expect(
        magicDnsNameFromStatus(
          <String, dynamic>{'BackendState': 'NeedsLogin'},
        ),
        isNull,
      );
    });
  });

  group('magicDnsSuffixFromStatus', () {
    test('prefers CurrentTailnet, then the top-level field', () {
      final payload = <String, dynamic>{
        'MagicDNSSuffix': 'top.ts.net',
        'CurrentTailnet': <String, dynamic>{'MagicDNSSuffix': 'current.ts.net.'},
      };

      expect(magicDnsSuffixFromStatus(payload), 'current.ts.net');
      payload.remove('CurrentTailnet');
      expect(magicDnsSuffixFromStatus(payload), 'top.ts.net');
    });

    test('is null when no suffix is reported', () {
      expect(magicDnsSuffixFromStatus(<String, dynamic>{}), isNull);
    });
  });
}
